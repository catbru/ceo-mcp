"""End-to-end tests through an in-process MCP client."""

from __future__ import annotations

import json

from mcp import Client

from ceo_mcp.tools import create_server


def payload(result):
    assert not result.is_error, result.content
    if getattr(result, "structured_content", None):
        return result.structured_content
    return json.loads(result.content[0].text)


async def test_tool_listing(state):
    async with Client(create_server(state)) as client:
        tools = {t.name for t in (await client.list_tools()).tools}
    assert {
        "ceo_search_studies",
        "ceo_get_study",
        "ceo_read_document",
        "ceo_list_variables",
        "ceo_describe_variables",
        "ceo_frequencies",
        "ceo_crosstab",
        "ceo_summarize",
    } <= tools


async def test_workflow(state):
    async with Client(create_server(state)) as client:
        res = payload(await client.call_tool("ceo_search_studies", {"has_microdata": True, "limit": 5}))
        assert res["studies"][0]["reo"] == "9999"
        assert res["total_matches"] == 4

        res = payload(await client.call_tool("ceo_get_study", {"reos": ["REO9999", "50"]}))
        assert [s["reo"] for s in res["studies"]] == ["9999", "50"]

        res = payload(await client.call_tool("ceo_read_document", {"reo": "9999", "search": "P29"}))
        assert res["hits"][0]["page"] == 2

        res = payload(await client.call_tool("ceo_list_variables", {"reos": ["9999"], "search": "ideologica"}))
        assert res["studies"][0]["variables"][0]["name"] == "ESQ_DRET"
        assert res["studies"][0]["detected_weight"] == "PONDERA"

        res = payload(
            await client.call_tool(
                "ceo_crosstab", {"reo": "9999", "row": "P29", "column": "SEXE", "drop_dk_na": True}
            )
        )
        assert res["method"]["weight"] == "PONDERA"

        res = payload(await client.call_tool("ceo_summarize", {"reo": "9999", "variable": "ESQ_DRET"}))
        assert 0 <= res["overall"]["mean"] <= 10


async def test_errors_are_actionable(state):
    async with Client(create_server(state)) as client:
        r = await client.call_tool("ceo_frequencies", {"reo": "9999", "variable": "NOPE"})
        assert r.is_error and "ceo_list_variables" in r.content[0].text
        r = await client.call_tool("ceo_list_variables", {"reos": ["50"]})
        assert r.is_error and "ceo_read_document" in r.content[0].text
