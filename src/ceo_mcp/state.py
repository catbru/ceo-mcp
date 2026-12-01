"""Server state: loaded datasets, extracted documents and the study registry.

The workflow is not strictly enforced as in INE's server, because researchers
often know the REO number of the study they want. Instead every step validates
its identifiers against the register or the loaded file and returns a
``BLOCKED`` message naming the tool that resolves the problem.
"""

from __future__ import annotations

import asyncio
from typing import Any

from .cache import LRUCache
from .client import CEOClient
from .config import Settings
from .documents import extract_pages
from .microdata import Dataset, choose_file, load_dataset
from .models import Study


class Blocked(ValueError):
    """Raised when a request cannot proceed; the message tells the model what to do."""


def normalise_reo(reo: str | int) -> str:
    s = str(reo).strip().upper().removeprefix("REO").strip()
    s = s.lstrip("0") or "0"
    if not s.isdigit():
        raise Blocked(f"BLOCKED: '{reo}' is not a valid REO number. Use ceo_search_studies to find studies.")
    return s


class State:
    def __init__(self, settings: Settings | None = None, client: CEOClient | None = None) -> None:
        self.settings = settings or Settings.from_env()
        self.client = client or CEOClient(self.settings)
        self.datasets: LRUCache[Dataset] = LRUCache(self.settings.max_loaded_datasets)
        self._dataset_locks: dict[tuple[str, int | None], asyncio.Lock] = {}

    async def study(self, reo: str | int) -> Study:
        reo_s = normalise_reo(reo)
        study = await self.client.get_study(reo_s)
        if study is None:
            raise Blocked(f"BLOCKED: REO {reo_s} is not in the register. Use ceo_search_studies to find studies.")
        return study

    async def dataset(self, reo: str | int, file_index: int | None = None) -> Dataset:
        reo_s = normalise_reo(reo)
        key = (reo_s, file_index)
        cached = self.datasets.get(key)
        if cached is not None:
            return cached
        lock = self._dataset_locks.setdefault(key, asyncio.Lock())
        async with lock:
            cached = self.datasets.get(key)
            if cached is not None:
                return cached
            study = await self.study(reo_s)
            if not study.microdata:
                docs = ", ".join(study.documents) or "none"
                raise Blocked(
                    f"BLOCKED: REO {reo_s} has no microdata in the register. "
                    f"Available documents: {docs}. Use ceo_read_document instead."
                )
            try:
                file = choose_file(study.microdata, file_index)
            except ValueError as exc:
                raise Blocked(f"BLOCKED: {exc}") from exc
            path = await self.client.download(file.url)
            try:
                ds = await asyncio.to_thread(load_dataset, reo_s, study.title, file, path)
            except ValueError as exc:
                raise Blocked(f"BLOCKED: {exc}") from exc
            self.datasets.set(key, ds)
            return ds

    async def document_pages(self, reo: str | int, document: str) -> tuple[Study, str, list[str]]:
        study = await self.study(reo)
        doc_key = document.strip().lower()
        if doc_key in ("questionari", "questionnaire"):
            doc_key = "questionari_1"
        if doc_key in ("informe", "informe_resultats", "report"):
            doc_key = "informe_resultats_1"
        url = study.documents.get(doc_key)
        if not url:
            available = ", ".join(study.documents) or "none"
            raise Blocked(f"BLOCKED: REO {study.reo} has no document '{document}'. Available: {available}.")
        path = await self.client.download(url)
        try:
            pages = await asyncio.to_thread(extract_pages, path)
        except ValueError as exc:
            raise Blocked(f"BLOCKED: {exc}") from exc
        return study, url, pages

    def loaded(self) -> list[dict[str, Any]]:
        return [
            {"reo": ds.reo, "title": ds.title, "file": ds.file.url, "n_rows": len(ds.df), "n_variables": ds.df.shape[1]}
            for ds in self.datasets._data.values()
        ]
