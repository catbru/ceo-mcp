"""Unit tests for record parsing, search parameters, loading and statistics."""

from __future__ import annotations

import numpy as np
import pytest

from ceo_mcp import stats
from ceo_mcp.documents import read_pages, search_pages
from ceo_mcp.microdata import is_dk_na_label
from ceo_mcp.models import Study
from ceo_mcp.state import Blocked, normalise_reo
from ceo_mcp.tools import build_search_params

from .conftest import make_survey


def test_study_from_record(records):
    s = Study.from_record(records[1])
    assert s.reo == "50"
    assert s.fieldwork is None and s.fieldwork_start is None  # "NA" cleaned
    assert s.sampling_error_numeric == 3
    assert set(s.documents) == {"fitxa_tecnica", "questionari_1", "informe_resultats_1"}
    assert not s.has_microdata
    bop = Study.from_record(records[3])
    assert [f.format for f in bop.microdata] == ["sav", "csv"]
    assert bop.fieldwork_start == "2026-03-02"


def test_normalise_reo():
    assert normalise_reo("REO0050") == "50"
    assert normalise_reo(1169) == "1169"
    with pytest.raises(Blocked):
        normalise_reo("abc")


def test_search_params():
    p = build_search_params(collection="bop", year_from=2020, has_microdata=True, query="independència")
    assert "colleccio_estudi = 'Baròmetres'" in p["$where"]
    assert "microdades_1 IS NOT NULL" in p["$where"]
    assert "2020-01-01T00:00:00" in p["$where"]
    assert p["$q"] == "independència"
    p = build_search_params(collection="omnibus")
    assert "'Òmnibus'" in p["$where"]
    p = build_search_params(promoter="Salut d'Ã")
    assert "''" in p["$where"]  # quotes escaped
    p = build_search_params(ceo_own_only=True)
    assert "Resta" not in p["$where"] and "Valors" in p["$where"]


def test_dk_na_labels():
    for lab in ("No ho sap", "No contesta", "NS/NC", "no ho sé", "No sap / No contesta"):
        assert is_dk_na_label(lab), lab
    for lab in ("Nacionalitat", "No", "Sí", "Nascut a Catalunya", None):
        assert not is_dk_na_label(lab), lab


async def test_dataset_loading_and_metadata(state):
    ds = await state.dataset("9999")
    assert ds.n_rows == 400
    # Only metadata is read until a column is needed.
    assert len(ds.loaded.columns) == 0
    assert ds.detect_weight() == "PONDERA"
    assert list(ds.loaded.columns) == ["PONDERA"]
    found = ds.search_variables("independent")
    assert [v["name"] for v in found] == ["P29"]
    desc = ds.describe_variable("ESQ_DRET")
    assert desc["declared_missing"] == [{"lo": 99, "hi": 99}]
    assert any(v["dk_na"] for v in desc["value_labels"])
    # Second call hits the in-memory cache.
    assert (await state.dataset("9999")) is ds


async def test_no_microdata_blocks(state):
    with pytest.raises(Blocked, match="no microdata"):
        await state.dataset("50")
    with pytest.raises(Blocked, match="not in the register"):
        await state.study("123456")


async def test_weighted_frequencies_match_manual(state):
    ds = await state.dataset("9999")
    res = stats.frequencies(ds, "P29")
    df = make_survey()
    w = df.groupby("P29")["PONDERA"].sum()
    expected = (w / w.sum() * 100).round(2)
    got = {r["code"]: r["percent"] for r in res["rows"]}
    assert got == {int(k): v for k, v in expected.items()}
    assert res["method"]["weight"] == "PONDERA"
    assert res["method"]["base_unweighted"] == 400

    res = stats.frequencies(ds, "P29", drop_dk_na=True)
    assert {r["code"] for r in res["rows"]} == {1, 2}
    excl = res["method"]["excluded"][0]
    assert excl["reason"] == "don't know / no answer" and excl["codes"] == [98, 99]
    sub = df[df.P29.isin([1, 2])]
    w = sub.groupby("P29")["PONDERA"].sum()
    assert res["rows"][0]["percent"] == round(float(w[1] / w.sum() * 100), 2)


async def test_unweighted_and_filters(state):
    ds = await state.dataset("9999")
    res = stats.frequencies(ds, "P29", weight="none", filters={"SEXE": [2]})
    df = make_survey()
    sub = df[df.SEXE == 2]
    assert res["method"]["base_unweighted"] == len(sub)
    assert res["method"]["weight"].startswith("none")
    assert res["method"]["filters"][0]["labels"] == ["Dona"]
    assert sum(r["n_unweighted"] for r in res["rows"]) == len(sub)


async def test_crosstab(state):
    ds = await state.dataset("9999")
    res = stats.crosstab(ds, "P29", "SEXE", drop_dk_na=True)
    df = make_survey().dropna(subset=["SEXE"])
    df = df[df.P29.isin([1, 2])]
    tab = df.groupby(["P29", "SEXE"])["PONDERA"].sum().unstack()
    pct = tab / tab.sum() * 100
    cell = res["rows"][0]["cells"][1]  # P29=1, SEXE=2
    assert cell["percent"] == round(float(pct.loc[1, 2]), 2)
    excluded = {e["reason"] for e in res["method"]["excluded"]}
    assert "system missing" in excluded
    assert 0 <= res["association"]["p_value"] <= 1
    assert res["columns"][0]["label"] == "Home"


async def test_summarize_excludes_declared_and_dk(state):
    ds = await state.dataset("9999")
    res = stats.summarize(ds, "ESQ_DRET", by="SEXE")
    df = make_survey()
    sub = df[(df.ESQ_DRET <= 10) & df.SEXE.notna()]
    expected = np.average(sub.ESQ_DRET, weights=sub.PONDERA)
    assert res["overall"]["mean"] == round(float(expected), 4)
    reasons = {e["reason"] for e in res["method"]["excluded"]}
    assert {"declared missing in SPSS file", "don't know / no answer"} <= reasons
    assert len(res["groups"]) == 2


async def test_bad_variable_is_blocked(state):
    ds = await state.dataset("9999")
    with pytest.raises(stats.AnalysisError, match="BLOCKED"):
        stats.frequencies(ds, "P999")
    # Case-insensitive resolution works.
    assert stats.frequencies(ds, "p29")["variable"]["name"] == "P29"
    # Close names are suggested.
    with pytest.raises(stats.AnalysisError, match="Similar names: PONDERA"):
        stats.frequencies(ds, "PONDERRA")


def test_search_snippets_keep_original_text():
    # The ligature expands to two characters when normalised; snippets must still
    # come from the original text, with accents and capitals.
    pages = ["Pregunta ﬁnal. 36. I, més concretament, vol que Catalunya esdevingui un Estat independent?"]
    hits = search_pages(pages, "estat independent", context_chars=20)
    assert len(hits) == 1
    assert hits[0]["snippet"] == "vingui un Estat independent?"


async def test_documents(state):
    study, url, pages = await state.document_pages("9999", "questionari")
    assert url.endswith("REO9999_questionari.pdf")
    assert len(pages) == 3
    hits = search_pages(pages, "estat independent")
    assert hits and hits[0]["page"] == 2
    res = read_pages(pages, 1, 1000)
    assert res["pages_total"] == 3 and "Questionari" in res["text"]
    with pytest.raises(Blocked, match="Available"):
        await state.document_pages("9999", "informe_resultats_2")
