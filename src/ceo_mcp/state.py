"""Server state: loaded datasets, extracted documents and the study registry.

The workflow is not strictly enforced as in INE's server, because researchers
often know the REO number of the study they want. Instead every step validates
its identifiers against the register or the loaded file and returns a
``BLOCKED`` message naming the tool that resolves the problem.

A source is either a REO number or the identifier of a merged dataset (see
``config.MERGED_DATASETS``). Merged files are not in the register and are
updated in place, so they are checked for new versions.
"""

from __future__ import annotations

import asyncio
from typing import Any

from .cache import LRUCache
from .client import CEOClient
from .config import MERGED_DATASETS, MERGED_FILES_BASE, Settings
from .documents import extract_pages
from .microdata import Dataset, choose_file, load_dataset, normalise
from .models import MicrodataFile, Study


class Blocked(ValueError):
    """Raised when a request cannot proceed; the message tells the model what to do."""


def merged_id(source: str | int) -> str | None:
    """The merged dataset identifier for ``source``, if it names one."""
    key = normalise(source).replace("-", "_").replace(" ", "_")
    for prefix in ("acumulat_", "acumulada_", "merged_"):
        key = key.removeprefix(prefix)
    return key if key in MERGED_DATASETS else None


def merged_files(dataset_id: str) -> list[MicrodataFile]:
    base = MERGED_FILES_BASE + dataset_id
    return [
        MicrodataFile(field="merged_sav", url=base + ".sav", format="sav"),
        MicrodataFile(field="merged_csv", url=base + ".csv", format="csv"),
    ]


def normalise_reo(reo: str | int) -> str:
    s = str(reo).strip().upper().removeprefix("REO").strip()
    s = s.lstrip("0") or "0"
    if not s.isdigit():
        raise Blocked(
            f"BLOCKED: '{reo}' is not a valid REO number or merged dataset. "
            "Use ceo_search_studies to find studies, or ceo_list_merged_datasets for merged files."
        )
    return s


class State:
    def __init__(self, settings: Settings | None = None, client: CEOClient | None = None) -> None:
        self.settings = settings or Settings.from_env()
        self.client = client or CEOClient(self.settings)
        self.datasets: LRUCache[Dataset] = LRUCache(self.settings.max_loaded_datasets)
        self._dataset_locks: dict[tuple[str, int | None], asyncio.Lock] = {}

    async def study(self, reo: str | int) -> Study:
        if merged_id(reo):
            raise Blocked(
                f"BLOCKED: '{reo}' is a merged dataset, not a study in the register. "
                "Use ceo_list_merged_datasets to describe it; its waves keep their REO numbers in the variable REO."
            )
        reo_s = normalise_reo(reo)
        study = await self.client.get_study(reo_s)
        if study is None:
            raise Blocked(f"BLOCKED: REO {reo_s} is not in the register. Use ceo_search_studies to find studies.")
        return study

    async def dataset(self, source: str | int, file_index: int | None = None) -> Dataset:
        mid = merged_id(source)
        ident = mid or normalise_reo(source)
        key = (ident, file_index)
        cached = self.datasets.get(key)
        if cached is not None and not mid:
            return cached
        lock = self._dataset_locks.setdefault(key, asyncio.Lock())
        async with lock:
            if mid:
                title = MERGED_DATASETS[mid]["title"]
                files = merged_files(mid)
            else:
                cached = self.datasets.get(key)
                if cached is not None:
                    return cached
                study = await self.study(ident)
                if not study.microdata:
                    docs = ", ".join(study.documents) or "none"
                    raise Blocked(
                        f"BLOCKED: REO {ident} has no microdata in the register. "
                        f"Available documents: {docs}. Use ceo_read_document instead."
                    )
                title, files = study.title, study.microdata
            try:
                file = choose_file(files, file_index)
            except ValueError as exc:
                raise Blocked(f"BLOCKED: {exc}") from exc
            refresh = self.settings.merged_refresh_seconds if mid else None
            path = await self.client.download(file.url, refresh_after=refresh)
            # A merged file downloaded again since it was loaded is read afresh.
            cached = self.datasets.get(key)
            if cached is not None and cached.path_mtime == path.stat().st_mtime:
                return cached
            try:
                ds = await asyncio.to_thread(load_dataset, ident, title, file, path, bool(mid))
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
            {
                "source": ds.reo,
                "merged": ds.merged,
                "title": ds.title,
                "file": ds.file.url,
                "n_rows": ds.n_rows,
                "n_variables": len(ds.variables),
                "columns_in_memory": len(ds.loaded.columns),
            }
            for ds in self.datasets._data.values()
        ]
