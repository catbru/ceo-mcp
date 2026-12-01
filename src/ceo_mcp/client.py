"""HTTP client for the REO register (Socrata SODA API) and its documents."""

from __future__ import annotations

import asyncio
import hashlib
import json
import os
import time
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

    @staticmethod
    def _meta_path(path: Path) -> Path:
        return path.with_name(path.name + ".meta.json")

    @staticmethod
    def _server_version(headers: httpx.Headers) -> dict[str, Any]:
        return {"last_modified": headers.get("last-modified"), "content_length": headers.get("content-length")}

    def _write_meta(self, path: Path, version: dict[str, Any]) -> None:
        self._meta_path(path).write_text(json.dumps({**version, "checked_at": time.time()}), encoding="utf-8")

    async def _is_stale(self, url: str, path: Path, refresh_after: float) -> bool:
        """Whether the server holds a newer version of a cached file.

        The server is asked at most once every ``refresh_after`` seconds. If it
        cannot be reached, the cached copy is kept.
        """
        meta_path = self._meta_path(path)
        try:
            meta = json.loads(meta_path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            meta = {}
        if time.time() - float(meta.get("checked_at", 0)) < refresh_after:
            return False
        try:
            resp = await self._http.head(url)
        except httpx.HTTPError:
            return False
        if resp.status_code != 200:
            return False
        current = self._server_version(resp.headers)
        if meta.get("last_modified") or meta.get("content_length"):
            stale = current != {k: meta.get(k) for k in current}
        else:
            # Downloaded before versions were recorded: compare sizes only.
            stale = current["content_length"] is not None and int(current["content_length"]) != path.stat().st_size
        if not stale:
            self._write_meta(path, current)
        return stale

    async def download(self, url: str, refresh_after: float | None = None) -> Path:
        """Download a register document to the disk cache and return its path.

        Published study files never change and are downloaded once. Files that
        are updated in place (merged microdata) pass ``refresh_after``, in seconds,
        and are downloaded again when the server reports a new version.
        """
        parsed = urlparse(url)
        if parsed.scheme != "https" or parsed.hostname != DOCUMENTS_HOST:
            raise CEOClientError(f"Refusing to download from an unexpected host: {parsed.hostname}")
        path = self._cache_path(url)
        stale_mtime = None
        if path.exists() and path.stat().st_size > 0:
            if refresh_after is None or not await self._is_stale(url, path, refresh_after):
                return path
            stale_mtime = path.stat().st_mtime
        lock = self._download_locks.setdefault(url, asyncio.Lock())
        async with lock:
            if path.exists() and path.stat().st_size > 0 and path.stat().st_mtime != stale_mtime:
                # Another task finished the download while this one waited.
                return path
            path.parent.mkdir(parents=True, exist_ok=True)
            tmp = path.with_suffix(path.suffix + ".part")
            size = 0
            try:
                async with self._http.stream("GET", url, timeout=self.settings.download_timeout) as resp:
                    if resp.status_code != 200:
                        raise CEOClientError(f"Download failed with HTTP {resp.status_code}: {url}")
                    version = self._server_version(resp.headers)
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
            self._write_meta(path, version)
        return path
