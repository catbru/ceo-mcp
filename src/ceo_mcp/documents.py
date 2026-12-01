"""Text extraction from register documents (questionnaires, reports, technical sheets)."""

from __future__ import annotations

import json
import re
import unicodedata
from pathlib import Path
from typing import Any

from pypdf import PdfReader

from .microdata import normalise


def extract_pages(path: Path) -> list[str]:
    """Extract text per page, caching the result next to the downloaded file."""
    cache = path.with_suffix(path.suffix + ".pages.json")
    if cache.exists():
        return json.loads(cache.read_text(encoding="utf-8"))
    if path.suffix.lower() != ".pdf":
        raise ValueError(f"Text extraction is only supported for PDF documents, not {path.suffix}.")
    reader = PdfReader(str(path))
    pages = []
    for page in reader.pages:
        try:
            text = page.extract_text() or ""
        except Exception:  # damaged pages should not abort the whole document
            text = ""
        pages.append(re.sub(r"[ \t]+\n", "\n", text))
    cache.write_text(json.dumps(pages, ensure_ascii=False), encoding="utf-8")
    return pages


def read_pages(pages: list[str], start_page: int = 1, max_chars: int = 12000) -> dict[str, Any]:
    if start_page < 1 or start_page > max(1, len(pages)):
        raise ValueError(f"start_page must be between 1 and {len(pages)}.")
    out, used, last = [], 0, start_page - 1
    for i in range(start_page - 1, len(pages)):
        text = pages[i]
        if used and used + len(text) > max_chars:
            break
        if not used and len(text) > max_chars:
            text = text[:max_chars] + "\n[page truncated]"
        out.append(f"--- page {i + 1} ---\n{text}")
        used += len(text)
        last = i + 1
    result: dict[str, Any] = {
        "pages_total": len(pages),
        "pages_returned": [start_page, last],
        "text": "\n".join(out),
    }
    if last < len(pages):
        result["next_start_page"] = last + 1
    if not "".join(pages).strip():
        result["warning"] = "No extractable text: the PDF is probably a scanned image."
    return result


def _normalise_with_offsets(text: str) -> tuple[str, list[int]]:
    """Normalise like normalise() but keep, for each output character, its offset in ``text``.

    Normalising the whole page at once changes its length whenever a character
    expands (ligatures, decomposed accents), which would misplace snippets.
    """
    chars: list[str] = []
    offsets: list[int] = []
    for i, ch in enumerate(text):
        for c in unicodedata.normalize("NFKD", ch):
            if not unicodedata.combining(c):
                chars.append(c.lower())
                offsets.append(i)
    return "".join(chars), offsets


def search_pages(pages: list[str], query: str, context_chars: int = 400, max_hits: int = 15) -> list[dict[str, Any]]:
    """Accent- and case-insensitive search returning snippets, in the original text, with page numbers."""
    needle = normalise(query)
    if not needle:
        return []
    hits: list[dict[str, Any]] = []
    for i, text in enumerate(pages):
        norm, offsets = _normalise_with_offsets(text)
        start = 0
        while len(hits) < max_hits:
            pos = norm.find(needle, start)
            if pos < 0:
                break
            first, last = offsets[pos], offsets[pos + len(needle) - 1]
            a = max(0, first - context_chars // 2)
            b = min(len(text), last + 1 + context_chars // 2)
            hits.append({"page": i + 1, "snippet": text[a:b].strip()})
            start = pos + len(needle)
    return hits
