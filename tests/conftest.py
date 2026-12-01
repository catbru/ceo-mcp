"""Shared fixtures: real register records, a synthetic SPSS file and a small PDF,
served through a mocked HTTP layer so that tests run offline."""

from __future__ import annotations

import json
import re
from pathlib import Path

import numpy as np
import pandas as pd
import pyreadstat
import pytest
import respx
import httpx

from ceo_mcp.client import CEOClient
from ceo_mcp.config import MERGED_FILES_BASE, REGISTRY_RESOURCE_URL, Settings
from ceo_mcp.state import State

FIXTURES = Path(__file__).parent / "fixtures"
DOCS = "https://documents.dadesobertes.gencat.cat/ceo/docs/"


def make_pdf(pages: list[str]) -> bytes:
    """Build a minimal valid PDF with one text line per page."""
    objs: list[bytes] = []
    n = len(pages)
    kids = " ".join(f"{3 + 2 * i} 0 R" for i in range(n))
    objs.append(b"<< /Type /Catalog /Pages 2 0 R >>")
    objs.append(f"<< /Type /Pages /Kids [{kids}] /Count {n} >>".encode())
    font_id = 3 + 2 * n
    for i, text in enumerate(pages):
        content_id = 4 + 2 * i
        objs.append(
            f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] "
            f"/Resources << /Font << /F1 {font_id} 0 R >> >> /Contents {content_id} 0 R >>".encode()
        )
        safe = text.replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)")
        stream = f"BT /F1 12 Tf 72 720 Td ({safe}) Tj ET".encode("latin-1")
        objs.append(b"<< /Length %d >>\nstream\n" % len(stream) + stream + b"\nendstream")
    objs.append(b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>")
    out = bytearray(b"%PDF-1.4\n")
    offsets = []
    for i, body in enumerate(objs, start=1):
        offsets.append(len(out))
        out += f"{i} 0 obj\n".encode() + body + b"\nendobj\n"
    xref = len(out)
    out += f"xref\n0 {len(objs) + 1}\n0000000000 65535 f \n".encode()
    for off in offsets:
        out += f"{off:010d} 00000 n \n".encode()
    out += f"trailer\n<< /Size {len(objs) + 1} /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF\n".encode()
    return bytes(out)


def make_survey() -> pd.DataFrame:
    rng = np.random.default_rng(42)
    n = 400
    df = pd.DataFrame(
        {
            "ORDRE": np.arange(1, n + 1, dtype=float),
            "SEXE": rng.choice([1.0, 2.0], n),
            "P29": rng.choice([1.0, 2.0, 98.0, 99.0], n, p=[0.4, 0.45, 0.1, 0.05]),
            "ESQ_DRET": rng.choice([float(x) for x in range(11)] + [98.0, 99.0], n),
            "PONDERA": rng.uniform(0.5, 1.5, n).round(4),
        }
    )
    df.loc[[3, 7], "SEXE"] = np.nan
    return df


@pytest.fixture(scope="session")
def sav_bytes(tmp_path_factory) -> bytes:
    path = tmp_path_factory.mktemp("sav") / "REO9999.sav"
    df = make_survey()
    pyreadstat.write_sav(
        df,
        str(path),
        column_labels={
            "ORDRE": "Identificador",
            "SEXE": "Sexe de la persona entrevistada",
            "P29": "Vol que Catalunya esdevingui un Estat independent?",
            "ESQ_DRET": "Autoubicació ideològica (0 extrema esquerra, 10 extrema dreta)",
            "PONDERA": "Coeficient de ponderació",
        },
        variable_value_labels={
            "SEXE": {1.0: "Home", 2.0: "Dona"},
            "P29": {1.0: "Sí", 2.0: "No", 98.0: "No ho sap", 99.0: "No contesta"},
            "ESQ_DRET": {0.0: "Extrema esquerra", 10.0: "Extrema dreta", 98.0: "No ho sap", 99.0: "No contesta"},
        },
        missing_ranges={"ESQ_DRET": [99.0]},
    )
    return path.read_bytes()


def make_merged() -> pd.DataFrame:
    """Three waves; the opinion question was not asked in the second one."""
    rng = np.random.default_rng(7)
    n = 300
    reo = np.repeat([1001.0, 1002.0, 1003.0], n // 3)
    p29 = rng.choice([1.0, 2.0, 98.0], n, p=[0.45, 0.45, 0.1])
    p29[reo == 1002.0] = np.nan
    return pd.DataFrame(
        {
            "PONDERA": rng.uniform(0.5, 1.5, n).round(4),
            "REO": reo,
            "ANY": np.repeat([2024.0, 2025.0, 2026.0], n // 3),
            "MES": np.repeat([3.0, 7.0, 11.0], n // 3),
            "SEXE": rng.choice([1.0, 2.0], n),
            "P29": p29,
            "SECCIO_TEORICA": rng.choice(["0801901001", "0801901002", "1707901001", "4314801001"], n),
            "CLUSTER_24": rng.choice([1.0, 2.0], n),
        }
    )


@pytest.fixture(scope="session")
def merged_bytes(tmp_path_factory) -> bytes:
    path = tmp_path_factory.mktemp("merged") / "merged.sav"
    pyreadstat.write_sav(
        make_merged(),
        str(path),
        column_labels={"REO": "Número REO", "P29": "Vol que Catalunya esdevingui un Estat independent?"},
        variable_value_labels={
            "SEXE": {1.0: "Home", 2.0: "Dona"},
            "P29": {1.0: "Sí", 2.0: "No", 98.0: "No ho sap"},
        },
    )
    return path.read_bytes()


@pytest.fixture
def merged_version() -> dict:
    """What the mocked server reports for the merged file; tests change it to publish a new version."""
    return {"last-modified": "Wed, 10 Dec 2025 10:00:00 GMT", "downloads": 0}


@pytest.fixture(scope="session")
def records() -> list[dict]:
    return json.loads((FIXTURES / "records.json").read_text(encoding="utf-8"))


@pytest.fixture
def mock_http(records, sav_bytes, merged_bytes, merged_version):
    pdf = make_pdf(
        [
            "Barometre d'Opinio Politica. Questionari.",
            "P29. Vol que Catalunya esdevingui un Estat independent? 1 Si 2 No",
            "ESQ_DRET. On s'ubicaria en una escala de 0 a 10?",
        ]
    )
    by_reo = {r["reo"]: r for r in records}

    def registry(request: httpx.Request) -> httpx.Response:
        params = dict(request.url.params)
        where = params.get("$where", "")
        if params.get("$select", "").startswith("count("):
            return httpx.Response(200, json=[{"n": str(len(records))}])
        m = re.fullmatch(r"reo = '(\d+)'", where)
        if m:
            rec = by_reo.get(m.group(1))
            return httpx.Response(200, json=[rec] if rec else [])
        rows = records
        if "microdades_1 IS NOT NULL" in where:
            rows = [r for r in rows if "microdades_1" in r]
        limit = int(params.get("$limit", 1000))
        return httpx.Response(200, json=rows[:limit])

    with respx.mock(assert_all_called=False) as router:
        router.get(REGISTRY_RESOURCE_URL).mock(side_effect=registry)
        router.get(DOCS + "REO9999_microdades_anonimitzades.sav").mock(
            return_value=httpx.Response(200, content=sav_bytes)
        )
        router.get(DOCS + "REO9999_questionari.pdf").mock(return_value=httpx.Response(200, content=pdf))

        def merged_headers() -> dict:
            return {"last-modified": merged_version["last-modified"], "content-length": str(len(merged_bytes))}

        def merged_get(request: httpx.Request) -> httpx.Response:
            merged_version["downloads"] += 1
            return httpx.Response(200, content=merged_bytes, headers=merged_headers())

        merged_url = MERGED_FILES_BASE + "bop_presencial.sav"
        router.get(merged_url).mock(side_effect=merged_get)
        router.head(merged_url).mock(side_effect=lambda request: httpx.Response(200, headers=merged_headers()))
        router.get(url__startswith=DOCS).mock(return_value=httpx.Response(404))
        yield router


@pytest.fixture
async def state(tmp_path, mock_http):
    settings = Settings(cache_dir=tmp_path / "cache")
    st = State(settings, CEOClient(settings))
    yield st
    await st.client.aclose()
