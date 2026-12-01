"""HTTP client for the REO register (Socrata SODA API) and its documents."""

from __future__ import annotations

import asyncio
import hashlib
import json
import os
from pathlib import Path
from typing import Any
from urllib.parse import unquote, urlparse

import httpx

from .cache import TTLCache
from .config import DOCUMENTS_HOST, REGISTRY_RESOURCE_URL, Settings
from .models import Study


class CEOClientError(RuntimeError):
    """Raised for network or data access problems, with a user-facing message."""


def soql_literal(value: str) -> str:
    """Quote a string for use inside a SoQL expression."""
    return "'" + str(value).replace("'", "''") + "'"


class CEOClient:
    def __init__(self, settings: Settings | None = None, http: httpx.AsyncClient | None = None) -> None:
        self.settings = settings or Settings.from_env()
        headers = {"User-Agent": self.settings.user_agent, "Accept": "application/json"}
        if self.settings.socrata_app_token:
            headers["X-App-Token"] = self.settings.socrata_app_token
        self._http = http or httpx.AsyncClient(
            headers=headers,
            timeout=self.settings.http_timeout,
            follow_redirects=True,
        )
        self._registry_cache: TTLCache[list[dict[str, Any]]] = TTLCache(self.settings.registry_ttl_seconds)
        self._download_locks: dict[str, asyncio.Lock] = {}

    async def aclose(self) -> None:
        await self._http.aclose()

    # ------------------------------------------------------------------ registry

    async def query(self, params: dict[str, Any]) -> list[dict[str, Any]]:
        key = json.dumps(params, sort_keys=True, ensure_ascii=False)
        cached = self._registry_cache.get(key)
        if cached is not None:
            return cached
        try:
            resp = await self._http.get(REGISTRY_RESOURCE_URL, params=params)
        except httpx.HTTPError as exc:
            raise CEOClientError(f"Could not reach the REO register: {exc}") from exc
        if resp.status_code != 200:
            detail = resp.text[:300]
            raise CEOClientError(f"REO register returned HTTP {resp.status_code}: {detail}")
        data = resp.json()
        if not isinstance(data, list):
            raise CEOClientError("Unexpected response from the REO register.")
        self._registry_cache.set(key, data)
        return data

    async def get_study(self, reo: str | int) -> Study | None:
        reo_s = str(reo).strip().upper().removeprefix("REO").lstrip("0") or "0"
        rows = await self.query({"$where": f"reo = {soql_literal(reo_s)}", "$limit": 1})
        if not rows:
            return None
        return Study.from_record(rows[0])

    async def get_studies(self, reos: list[str | int]) -> dict[str, Study]:
        results = await asyncio.gather(*(self.get_study(r) for r in reos))
        return {s.reo: s for s in results if s is not None}

    # ----------------------------------------------------------------- downloads

    def _cache_path(self, url: str) -> Path:
        parsed = urlparse(url)
        name = os.path.basename(unquote(parsed.path)) or "file"
        digest = hashlib.sha1(url.encode()).hexdigest()[:10]
        return self.settings.cache_dir / "files" / f"{digest}_{name}"

    async def download(self, url: str) -> Path:
        """Download a register document to the disk cache and return its path."""
        parsed = urlparse(url)
        if parsed.scheme != "https" or parsed.hostname != DOCUMENTS_HOST:
            raise CEOClientError(f"Refusing to download from an unexpected host: {parsed.hostname}")
        path = self._cache_path(url)
        if path.exists() and path.stat().st_size > 0:
            return path
        lock = self._download_locks.setdefault(url, asyncio.Lock())
        async with lock:
            if path.exists() and path.stat().st_size > 0:
                return path
            path.parent.mkdir(parents=True, exist_ok=True)
            tmp = path.with_suffix(path.suffix + ".part")
            size = 0
            try:
                async with self._http.stream("GET", url, timeout=self.settings.download_timeout) as resp:
                    if resp.status_code != 200:
                        raise CEOClientError(f"Download failed with HTTP {resp.status_code}: {url}")
                    with open(tmp, "wb") as fh:
                        async for chunk in resp.aiter_bytes():
                            size += len(chunk)
                            if size > self.settings.max_download_bytes:
                                raise CEOClientError(
                                    f"File exceeds the download limit of "
                                    f"{self.settings.max_download_bytes // (1024 * 1024)} MB: {url}"
                                )
                            fh.write(chunk)
            except httpx.HTTPError as exc:
                tmp.unlink(missing_ok=True)
                raise CEOClientError(f"Download failed: {url}: {exc}") from exc
            except BaseException:
                tmp.unlink(missing_ok=True)
                raise
            tmp.replace(path)
        return path
