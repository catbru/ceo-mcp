"""MCP server definition and tools."""

from __future__ import annotations

import asyncio
import functools
from typing import Any, Awaitable, Callable, Literal, TypeVar

from mcp.server.mcpserver import MCPServer
from mcp.server.mcpserver.exceptions import ToolError
from mcp.types import ToolAnnotations

from . import stats
from .client import CEOClientError, soql_literal
from .config import MERGED_DATASETS, MERGED_PAGE_URL, REGISTRY_PUBLIC_URL
from .documents import read_pages, search_pages
from .microdata import normalise
from .models import Study
from .state import Blocked, State, merged_files

INSTRUCTIONS = """\
Access to the Registre d'Estudis d'Opinió (REO) of the Centre d'Estudis d'Opinió
(CEO, Generalitat de Catalunya): metadata for every registered opinion study,
its documents (technical sheet, questionnaires, reports) and, where published,
its anonymised microdata.

Recommended workflow:
1. ceo_search_studies to find studies (or ceo_get_study if the REO number is known).
2. ceo_read_document to read question wording in the questionnaire.
3. ceo_list_variables to find variables in the microdata, then
   ceo_describe_variables to see codes, value labels and declared missing values.
4. ceo_frequencies, ceo_crosstab or ceo_summarize for weighted estimates.

Merged datasets hold several waves of a series in one file (e.g. every
face-to-face Baròmetre since 2014). ceo_list_merged_datasets lists them; their
identifier (e.g. "bop_presencial") replaces the REO number in the microdata
tools, and ceo_trend gives the distribution of a variable in each wave.

Always report the REO number (or merged dataset), the weight used and the base (n) with any figure,
taken from the 'method' block of the result. Labels are in Catalan, as published.
Variable names and codes differ across waves: check them in each study rather
than assuming they carry over.
"""

READ_ONLY = ToolAnnotations(readOnlyHint=True, idempotentHint=True, openWorldHint=True)

# Collections in the register, used to match user input without depending on accents or case.
KNOWN_COLLECTIONS = (
    "Baròmetres",
    "Òmnibus",
    "Sociopolítics",
    "Informes",
    "Valoracions del Govern",
    "Debats",
    "Valors",
    "Metodològic",
    "Longitudinals",
    "Resta d'estudis de la Generalitat",
)
COLLECTION_ALIASES = {
    "bop": "Baròmetres",
    "barometre": "Baròmetres",
    "barometer": "Baròmetres",
    "omnibus": "Òmnibus",
    "sociopolitic": "Sociopolítics",
    "panel": "Longitudinals",
    "longitudinal": "Longitudinals",
    "metodologic": "Metodològic",
    "methodological": "Metodològic",
    "resta": "Resta d'estudis de la Generalitat",
    "other": "Resta d'estudis de la Generalitat",
}
CEO_OWN_COLLECTIONS = tuple(c for c in KNOWN_COLLECTIONS if not c.startswith("Resta"))

SEARCH_FIELDS = (
    "reo,t_tol_estudi,colleccio_estudi,dia_inici_treball_de_camp,dia_final_treball_de_camp,"
    "data_de_treball_de_camp,metodologia_enquesta,m_tode_de_recollida_de_dades,"
    "mostra_estudis_quantitatius,descriptors,microdades_1"
)

T = TypeVar("T")


def _match_collection(value: str) -> str | None:
    n = normalise(value)
    for alias, target in COLLECTION_ALIASES.items():
        if n.startswith(alias):
            return target
    for c in KNOWN_COLLECTIONS:
        if normalise(c).startswith(n) or n in normalise(c):
            return c
    return None


def build_search_params(
    query: str | None = None,
    collection: str | None = None,
    descriptor: str | None = None,
    year_from: int | None = None,
    year_to: int | None = None,
    methodology: str | None = None,
    has_microdata: bool | None = None,
    ceo_own_only: bool = False,
    promoter: str | None = None,
) -> dict[str, Any]:
    where: list[str] = []
    if collection:
        matched = _match_collection(collection)
        if matched:
            where.append(f"colleccio_estudi = {soql_literal(matched)}")
        else:
            where.append(f"upper(colleccio_estudi) like {soql_literal('%' + collection.upper() + '%')}")
    if ceo_own_only:
        where.append("colleccio_estudi in (" + ", ".join(soql_literal(c) for c in CEO_OWN_COLLECTIONS) + ")")
    if descriptor:
        where.append(f"upper(descriptors) like {soql_literal('%' + descriptor.upper() + '%')}")
    if promoter:
        where.append(f"upper(promotors_estudi) like {soql_literal('%' + promoter.upper() + '%')}")
    if methodology:
        m = normalise(methodology)
        m = {"quantitative": "quantitativa", "qualitative": "qualitativa", "mixed": "mixta"}.get(m, m)
        where.append(f"metodologia_enquesta = {soql_literal(m)}")
    if has_microdata is True:
        where.append("microdades_1 IS NOT NULL")
    elif has_microdata is False:
        where.append("microdades_1 IS NULL")
    if year_from:
        d = soql_literal(f"{int(year_from):04d}-01-01T00:00:00")
        where.append(
            f"(dia_inici_treball_de_camp >= {d} OR "
            f"(dia_inici_treball_de_camp IS NULL AND data_d_alta_al_reo >= {d}))"
        )
    if year_to:
        d = soql_literal(f"{int(year_to) + 1:04d}-01-01T00:00:00")
        where.append(
            f"(dia_inici_treball_de_camp < {d} OR "
            f"(dia_inici_treball_de_camp IS NULL AND data_d_alta_al_reo < {d}))"
        )
    params: dict[str, Any] = {}
    if where:
        params["$where"] = " AND ".join(where)
    if query:
        params["$q"] = query
    return params


def _guard(fn: Callable[..., Awaitable[T]]) -> Callable[..., Awaitable[T]]:
    """Turn expected failures into tool errors the model can act on."""

    @functools.wraps(fn)
    async def wrapper(*args: Any, **kwargs: Any) -> T:
        try:
            return await fn(*args, **kwargs)
        except (Blocked, stats.AnalysisError, CEOClientError) as exc:
            raise ToolError(str(exc)) from exc

    return wrapper


def create_server(state: State | None = None) -> MCPServer:
    state = state or State()
    mcp = MCPServer(name="ceo", title="Centre d'Estudis d'Opinió (REO)", instructions=INSTRUCTIONS, version="0.1.0")

    # ------------------------------------------------------------------ studies

    @mcp.tool(annotations=READ_ONLY)
    @_guard
    async def ceo_search_studies(
        query: str | None = None,
        collection: str | None = None,
        descriptor: str | None = None,
        year_from: int | None = None,
        year_to: int | None = None,
        methodology: Literal["quantitativa", "qualitativa", "mixta"] | None = None,
        has_microdata: bool | None = None,
        ceo_own_only: bool = False,
        promoter: str | None = None,
        order: Literal["newest", "oldest"] = "newest",
        limit: int = 20,
        offset: int = 0,
    ) -> dict[str, Any]:
        """Search the REO register of opinion studies.

        Args:
            query: Full-text search over all fields (e.g. "independència", "habitatge", "BOP 2025").
            collection: CEO collection: Baròmetres (BOP), Òmnibus, Sociopolítics, Informes,
                Valoracions del Govern, Debats, Valors, Metodològic, Longitudinals, or
                "Resta d'estudis de la Generalitat" (studies by other Generalitat units).
                Accents and case are ignored; "bop" maps to Baròmetres.
            descriptor: Thematic area substring, e.g. "Política", "Salut", "Educació".
            year_from: First fieldwork year (falls back to registration date when fieldwork dates are missing).
            year_to: Last fieldwork year, inclusive.
            methodology: quantitativa, qualitativa or mixta.
            has_microdata: true to return only studies with downloadable microdata.
            ceo_own_only: true to exclude studies commissioned by other Generalitat units.
            promoter: Substring of the promoting department or unit.
            order: newest or oldest by registration date.
            limit: Maximum results (1 to 100).
            offset: Offset for pagination.
        """
        limit = max(1, min(int(limit), 100))
        base = build_search_params(
            query, collection, descriptor, year_from, year_to, methodology, has_microdata, ceo_own_only, promoter
        )
        params = {
            **base,
            "$select": SEARCH_FIELDS,
            "$order": f"data_d_alta_al_reo {'DESC' if order == 'newest' else 'ASC'}, reo",
            "$limit": limit,
            "$offset": max(0, int(offset)),
        }
        count_params = {**base, "$select": "count(reo) AS n"}
        rows, count = await asyncio.gather(state.client.query(params), state.client.query(count_params))
        total = int(count[0].get("n", 0)) if count else None
        results = [Study.from_record(r).summary_row() for r in rows]
        out: dict[str, Any] = {
            "total_matches": total,
            "returned": len(results),
            "offset": int(offset),
            "studies": results,
            "query": base,
            "source": REGISTRY_PUBLIC_URL,
        }
        if total is not None and int(offset) + len(results) < total:
            out["next_offset"] = int(offset) + len(results)
        return out

    @mcp.tool(annotations=READ_ONLY)
    @_guard
    async def ceo_get_study(reos: list[str]) -> dict[str, Any]:
        """Full register record for one or more studies: fieldwork, universe, sample,
        sampling error, promoter, summary, and links to every document and microdata file.

        Args:
            reos: REO numbers, e.g. ["1169"] or ["REO1167", "1169"]. Up to 20.
        """
        if not reos:
            raise ToolError("Provide at least one REO number.")
        studies = await asyncio.gather(*(state.study(r) for r in reos[:20]), return_exceptions=True)
        out, errors = [], []
        for reo, s in zip(reos, studies):
            if isinstance(s, Exception):
                errors.append({"reo": reo, "error": str(s)})
            else:
                out.append(s.to_dict())
        if not out and errors:
            raise ToolError("; ".join(e["error"] for e in errors))
        return {"studies": out, "errors": errors} if errors else {"studies": out}

    # ---------------------------------------------------------------- documents

    @mcp.tool(annotations=READ_ONLY)
    @_guard
    async def ceo_read_document(
        reo: str,
        document: str = "questionari_1",
        search: str | None = None,
        start_page: int = 1,
        max_chars: int = 12000,
    ) -> dict[str, Any]:
        """Read the text of a study document (PDF), or search within it.

        Args:
            reo: REO number.
            document: fitxa_tecnica, questionari_1..4, guio_1..2, informe_resultats_1..3,
                taules_estadistiques_1..2 or altres_documents_1..3 (see ceo_get_study).
            search: If given, return snippets around each match (accent- and case-insensitive),
                e.g. a variable name such as "P29" or a phrase such as "independent".
            start_page: First page to return when reading.
            max_chars: Approximate maximum characters to return (1000 to 40000).
        """
        study, url, pages = await state.document_pages(reo, document)
        base = {"reo": study.reo, "title": study.title, "document": document, "url": url}
        if search:
            hits = search_pages(pages, search)
            return {**base, "search": search, "pages_total": len(pages), "hits": hits}
        return {**base, **read_pages(pages, start_page, max(1000, min(int(max_chars), 40000)))}

    # ---------------------------------------------------------------- microdata

    @mcp.tool(annotations=READ_ONLY)
    @_guard
    async def ceo_list_variables(
        reos: list[str],
        search: str | None = None,
        include_value_labels: bool = False,
        file_index: int | None = None,
        limit: int = 200,
    ) -> dict[str, Any]:
        """List or search the variables in the microdata of one or more studies.

        Downloads and caches the microdata on first use. Searching several studies at
        once helps find the equivalent item across waves (names often differ).

        Args:
            reos: REO numbers or merged dataset ids (up to 10).
            search: Words that must all appear in the variable name or label
                (accent- and case-insensitive), e.g. "independencia" or "sentiment pertinença".
            include_value_labels: Also search within value labels.
            file_index: Which microdata file to use (1-5) when a study has several; default
                picks the .sav file.
            limit: Maximum variables returned per study.
        """
        if not reos:
            raise ToolError("Provide at least one REO number.")

        async def one(reo: str) -> dict[str, Any]:
            ds = await state.dataset(reo, file_index)
            found = ds.search_variables(search, include_value_labels)
            res: dict[str, Any] = {
                "reo": ds.reo,
                "title": ds.title,
                "file": ds.file.url,
                "n_rows": ds.n_rows,
                "n_variables": len(ds.variables),
                "detected_weight": ds.detect_weight(),
                **({"design_variables": dv} if (dv := ds.design_variables()) else {}),
                "matches": len(found),
                "variables": found[: max(1, int(limit))],
            }
            if ds.notes:
                res["notes"] = ds.notes
            return res

        results = await asyncio.gather(*(one(r) for r in reos[:10]), return_exceptions=True)
        out, errors = [], []
        for reo, r in zip(reos, results):
            if isinstance(r, Exception):
                errors.append({"reo": reo, "error": str(r)})
            else:
                out.append(r)
        if not out and errors:
            raise ToolError("; ".join(e["error"] for e in errors))
        return {"studies": out, "errors": errors} if errors else {"studies": out}

    @mcp.tool(annotations=READ_ONLY)
    @_guard
    async def ceo_describe_variables(
        reo: str, variables: list[str], file_index: int | None = None
    ) -> dict[str, Any]:
        """Variable label, value labels (codes), declared missing values and range for
        variables in a study's microdata. Value labels flagged dk_na are "no ho sap" /
        "no contesta" type categories.

        Args:
            reo: REO number, or a merged dataset id such as "bop_presencial".
            variables: Variable names, as returned by ceo_list_variables.
            file_index: Microdata file (1-5), if the study has several.
        """
        ds = await state.dataset(reo, file_index)
        out, missing = [], []
        for v in variables:
            name = ds.resolve(v)
            if name is None:
                missing.append(v)
            else:
                out.append(ds.describe_variable(name))
        res: dict[str, Any] = {"reo": ds.reo, "title": ds.title, "variables": out}
        if missing:
            res["not_found"] = missing
            suggestions = {v: s for v in missing if (s := ds.similar_variables(v))}
            if suggestions:
                res["similar_names"] = suggestions
            res["hint"] = "Use ceo_list_variables with a search term to find the exact names."
        return res

    async def _run(reo: str, file_index: int | None, fn: Callable[..., dict[str, Any]], *args: Any, **kw: Any):
        ds = await state.dataset(reo, file_index)
        return await asyncio.to_thread(fn, ds, *args, **kw)

    @mcp.tool(annotations=READ_ONLY)
    @_guard
    async def ceo_frequencies(
        reo: str,
        variable: str,
        weight: str = "auto",
        filters: dict[str, list[float]] | None = None,
        drop_dk_na: bool = False,
        exclude_codes: dict[str, list[float]] | None = None,
        keep_declared_missing: bool = False,
        file_index: int | None = None,
    ) -> dict[str, Any]:
        """Weighted frequency distribution of one variable. Look up variable names and codes
        with ceo_list_variables and ceo_describe_variables first, and report the REO number,
        weight and base (n) from the 'method' block with any figure.

        Args:
            reo: REO number, or a merged dataset id such as "bop_presencial".
            weight: "auto" (detect the weight variable, e.g. PONDERA), "none" for unweighted,
                or a variable name.
            filters: Keep only cases with these codes, e.g. {"SEXE": [2], "EDAT_GR": [1, 2]}.
            drop_dk_na: Exclude categories labelled as "no ho sap" / "no contesta".
            exclude_codes: Further codes to exclude per variable, e.g. {"P29": [98, 99]}.
            keep_declared_missing: Keep values declared missing in the SPSS file.
            file_index: Microdata file (1-5), if the study has several.
            variable: Variable name.
        """
        return await _run(
            reo, file_index, stats.frequencies, variable,
            weight=weight, filters=filters, drop_dk_na=drop_dk_na,
            exclude_codes=exclude_codes, keep_declared_missing=keep_declared_missing,
        )

    @mcp.tool(annotations=READ_ONLY)
    @_guard
    async def ceo_crosstab(
        reo: str,
        row: str,
        column: str,
        percent: Literal["column", "row", "total", "none"] = "column",
        weight: str = "auto",
        filters: dict[str, list[float]] | None = None,
        drop_dk_na: bool = False,
        exclude_codes: dict[str, list[float]] | None = None,
        keep_declared_missing: bool = False,
        file_index: int | None = None,
    ) -> dict[str, Any]:
        """Weighted crosstab of two variables, with unweighted and weighted cell counts,
        column bases, and Pearson chi-square / Cramer's V (weights normalised to n).
        Report the REO number, weight and base (n) from the 'method' block with any figure.

        Args:
            reo: REO number, or a merged dataset id such as "bop_presencial".
            weight: "auto" (detect the weight variable, e.g. PONDERA), "none" for unweighted,
                or a variable name.
            filters: Keep only cases with these codes, e.g. {"SEXE": [2], "EDAT_GR": [1, 2]}.
            drop_dk_na: Exclude categories labelled as "no ho sap" / "no contesta".
            exclude_codes: Further codes to exclude per variable, e.g. {"P29": [98, 99]}.
            keep_declared_missing: Keep values declared missing in the SPSS file.
            file_index: Microdata file (1-5), if the study has several.
            row: Row variable.
            column: Column variable.
            percent: column, row, total or none.
        """
        return await _run(
            reo, file_index, stats.crosstab, row, column,
            percent=percent, weight=weight, filters=filters, drop_dk_na=drop_dk_na,
            exclude_codes=exclude_codes, keep_declared_missing=keep_declared_missing,
        )

    @mcp.tool(annotations=READ_ONLY)
    @_guard
    async def ceo_summarize(
        reo: str,
        variable: str,
        by: str | None = None,
        weight: str = "auto",
        filters: dict[str, list[float]] | None = None,
        drop_dk_na: bool = True,
        exclude_codes: dict[str, list[float]] | None = None,
        keep_declared_missing: bool = False,
        file_index: int | None = None,
    ) -> dict[str, Any]:
        """Weighted mean, standard deviation and approximate standard error of a numeric
        variable (e.g. a 0-10 scale), optionally by groups of another variable.
        Don't-know and no-answer codes are excluded by default. Report the REO number,
        weight and base (n) from the 'method' block with any figure.

        Args:
            reo: REO number, or a merged dataset id such as "bop_presencial".
            weight: "auto" (detect the weight variable, e.g. PONDERA), "none" for unweighted,
                or a variable name.
            filters: Keep only cases with these codes, e.g. {"SEXE": [2], "EDAT_GR": [1, 2]}.
            drop_dk_na: Exclude categories labelled as "no ho sap" / "no contesta".
            exclude_codes: Further codes to exclude per variable, e.g. {"P29": [98, 99]}.
            keep_declared_missing: Keep values declared missing in the SPSS file.
            file_index: Microdata file (1-5), if the study has several.
            variable: Numeric variable to summarise.
            by: Optional grouping variable.
        """
        return await _run(
            reo, file_index, stats.summarize, variable, by,
            weight=weight, filters=filters, drop_dk_na=drop_dk_na,
            exclude_codes=exclude_codes, keep_declared_missing=keep_declared_missing,
        )

    @mcp.tool(annotations=READ_ONLY)
    @_guard
    async def ceo_trend(
        reo: str,
        variable: str,
        wave: str | None = None,
        weight: str = "auto",
        filters: dict[str, list[float]] | None = None,
        drop_dk_na: bool = False,
        exclude_codes: dict[str, list[float]] | None = None,
        keep_declared_missing: bool = False,
        file_index: int | None = None,
    ) -> dict[str, Any]:
        """Weighted distribution of one variable in each wave of a merged dataset: for
        every wave, its REO number, year and month, base and percentages. Waves in the
        file where the question was not asked are listed separately. Check that question
        wording and codes did not change across waves before reading the series as a trend.
        Report the dataset, weight and bases from the 'method' block with any figure.

        Args:
            reo: Merged dataset id, e.g. "bop_presencial" (see ceo_list_merged_datasets).
            variable: Variable name.
            wave: Variable identifying waves; default REO.
            weight: "auto" (detect the weight variable, e.g. PONDERA), "none" for unweighted,
                or a variable name.
            filters: Keep only cases with these codes, e.g. {"SEXE": [2], "ANY": [2024, 2025]}.
            drop_dk_na: Exclude categories labelled as "no ho sap" / "no contesta".
            exclude_codes: Further codes to exclude per variable, e.g. {"P29": [98, 99]}.
            keep_declared_missing: Keep values declared missing in the SPSS file.
            file_index: Microdata file, if the dataset has several.
        """
        return await _run(
            reo, file_index, stats.trend, variable, wave,
            weight=weight, filters=filters, drop_dk_na=drop_dk_na,
            exclude_codes=exclude_codes, keep_declared_missing=keep_declared_missing,
        )

    @mcp.tool(annotations=READ_ONLY)
    async def ceo_list_merged_datasets() -> dict[str, Any]:
        """Merged CEO microdata files, each holding several waves of a series (e.g. every
        face-to-face Baròmetre since 2014). They are not in the register: use the id in
        place of a REO number in ceo_list_variables, ceo_describe_variables, ceo_frequencies,
        ceo_crosstab, ceo_summarize and ceo_trend. Each record keeps the REO number of its
        wave in the variable REO. Files are downloaded on first use (the face-to-face
        Baròmetre is about 250 MB) and checked daily for new versions.
        """
        datasets = []
        for mid, info in MERGED_DATASETS.items():
            sav = merged_files(mid)[0]
            path = state.client._cache_path(sav.url)
            datasets.append(
                {
                    "id": mid,
                    "title": info["title"],
                    "coverage": info["coverage"],
                    "url": sav.url,
                    "downloaded": path.exists(),
                    **({"size_mb": round(path.stat().st_size / 2**20, 1)} if path.exists() else {}),
                }
            )
        return {"datasets": datasets, "source": MERGED_PAGE_URL}

    @mcp.tool(annotations=READ_ONLY)
    async def ceo_loaded_datasets() -> dict[str, Any]:
        """Microdata files currently loaded in memory in this session."""
        return {"datasets": state.loaded(), "cache_dir": str(state.settings.cache_dir)}

    return mcp
