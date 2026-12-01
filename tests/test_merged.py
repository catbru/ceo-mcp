"""Merged datasets: identifiers, lazy loading, trends by wave and refresh of new versions."""

from __future__ import annotations

import json

import numpy as np
import pytest
from mcp import Client

from ceo_mcp import stats
from ceo_mcp.state import Blocked, merged_id
from ceo_mcp.tools import create_server

from .conftest import make_merged


def test_merged_ids():
    assert merged_id("bop_presencial") == "bop_presencial"
    assert merged_id("BOP-Presencial") == "bop_presencial"
    assert merged_id("acumulat bop presencial") == "bop_presencial"
    assert merged_id("1169") is None


async def test_merged_dataset_loads_lazily(state):
    ds = await state.dataset("bop_presencial")
    assert ds.merged and ds.n_rows == 300
    assert "P29" in ds.variables and len(ds.loaded.columns) == 0
    assert ds.design_variables() == {"cluster": ["SECCIO_TEORICA"], "strata": ["CLUSTER_24"]}
    res = stats.frequencies(ds, "SEXE")
    assert set(ds.loaded.columns) == {"SEXE", "PONDERA"}
    assert res["method"]["dataset"] == "bop_presencial" and "reo" not in res["method"]
    assert res["method"]["design_variables_in_file"]["cluster"] == ["SECCIO_TEORICA"]


async def test_merged_dataset_is_not_a_study(state):
    with pytest.raises(Blocked, match="ceo_list_merged_datasets"):
        await state.study("bop_presencial")
    with pytest.raises(Blocked, match="merged dataset"):
        await state.dataset("bop_unknown")


async def test_trend_by_wave(state):
    ds = await state.dataset("bop_presencial")
    res = stats.trend(ds, "P29", drop_dk_na=True)
    df = make_merged()
    assert [w["wave"] for w in res["waves"]] == [1001, 1003]
    assert res["waves_without_data"] == [1002]
    assert [c["label"] for c in res["categories"]] == ["Sí", "No"]
    first = res["waves"][0]
    assert first["any"] == 2024 and first["mes"] == 3
    sub = df[(df.REO == 1001) & df.P29.isin([1, 2])]
    expected = 100 * sub.loc[sub.P29 == 1, "PONDERA"].sum() / sub.PONDERA.sum()
    assert first["percent"][0] == round(float(expected), 2)
    assert first["n_unweighted"] == len(sub)
    assert np.isclose(sum(first["percent"]), 100, atol=0.02)


async def test_trend_needs_a_wave_variable(state):
    ds = await state.dataset("9999")
    with pytest.raises(stats.AnalysisError, match="merged"):
        stats.trend(ds, "P29")


async def test_new_version_is_downloaded(state, merged_version):
    await state.dataset("bop_presencial")
    assert merged_version["downloads"] == 1
    # Within the refresh interval the server is not asked again.
    await state.dataset("bop_presencial")
    assert merged_version["downloads"] == 1
    # Once the interval has passed, a new version on the server is downloaded.
    object.__setattr__(state.settings, "merged_refresh_seconds", 0)
    await state.dataset("bop_presencial")
    assert merged_version["downloads"] == 1
    merged_version["last-modified"] = "Wed, 14 Oct 2026 09:22:50 GMT"
    ds = await state.dataset("bop_presencial")
    assert merged_version["downloads"] == 2
    assert ds.n_rows == 300


async def test_merged_tools(state):
    async with Client(create_server(state)) as client:
        r = await client.call_tool("ceo_list_merged_datasets", {})
        res = r.structured_content or json.loads(r.content[0].text)
        ids = [d["id"] for d in res["datasets"]]
        assert ids[0] == "bop_presencial" and len(ids) == 8
        r = await client.call_tool("ceo_trend", {"reo": "bop_presencial", "variable": "P29"})
        assert not r.is_error
        res = r.structured_content or json.loads(r.content[0].text)
        assert res["waves_without_data"] == [1002]
