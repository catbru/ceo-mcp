"""Weighted descriptive statistics on CEO microdata.

Every result carries a ``method`` block stating the weight, the filters, the
categories excluded and the bases, so that figures can be reported with their
provenance. Estimates are descriptive: no design-based standard errors are
computed, because the register does not publish strata or cluster identifiers
for most studies.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Any, Literal

import numpy as np
import pandas as pd

from .microdata import Dataset, format_code, is_dk_na_label


class AnalysisError(ValueError):
    """Raised for invalid analysis requests, with a user-facing message."""


WeightArg = str | None  # "auto", "none" or a variable name


@dataclass
class Prepared:
    data: pd.DataFrame
    weight: pd.Series
    weight_var: str | None
    method: dict[str, Any] = field(default_factory=dict)


def _require(ds: Dataset, name: str, role: str) -> str:
    resolved = ds.resolve(name)
    if resolved is None:
        similar = ds.similar_variables(name)
        hint = f" Similar names: {', '.join(similar)}." if similar else ""
        raise AnalysisError(
            f"BLOCKED: {role} variable '{name}' does not exist in REO {ds.reo}.{hint} "
            "Call ceo_list_variables to find the exact variable name."
        )
    return resolved


def _resolve_weight(ds: Dataset, weight: WeightArg) -> str | None:
    if weight is None or str(weight).lower() == "auto":
        return ds.detect_weight()
    if str(weight).lower() in ("none", "unweighted", ""):
        return None
    return _require(ds, str(weight), "weight")


def prepare(
    ds: Dataset,
    variables: list[str],
    weight: WeightArg = "auto",
    filters: dict[str, list[Any]] | None = None,
    drop_dk_na: bool = False,
    exclude_codes: dict[str, list[Any]] | None = None,
    keep_declared_missing: bool = False,
) -> Prepared:
    weight_var = _resolve_weight(ds, weight)
    resolved_filters: dict[str, list[Any]] = {}
    for name, codes in (filters or {}).items():
        resolved_filters[_require(ds, name, "filter")] = codes if isinstance(codes, (list, tuple)) else [codes]
    resolved_excludes: dict[str, list[Any]] = {}
    for name, codes in (exclude_codes or {}).items():
        resolved_excludes[_require(ds, name, "exclude_codes")] = codes if isinstance(codes, (list, tuple)) else [codes]

    # Read only the columns this analysis needs.
    df = ds.frame([*variables, *resolved_filters, *resolved_excludes, *([weight_var] if weight_var else [])])
    mask = pd.Series(True, index=df.index)
    method: dict[str, Any] = {
        **({"dataset": ds.reo, "merged_file": True} if ds.merged else {"reo": ds.reo}),
        "study": ds.title,
        "file": ds.file.url,
        "weight": weight_var or "none (unweighted)",
        "rows_in_file": ds.n_rows,
    }

    applied_filters = []
    for var, codes in resolved_filters.items():
        mask &= df[var].isin(codes)
        labels = ds.labels_for(var)
        applied_filters.append(
            {"variable": var, "keep_codes": [format_code(c) for c in codes],
             "labels": [labels.get(format_code(c)) for c in codes]}
        )
    if applied_filters:
        method["filters"] = applied_filters
        method["rows_after_filters"] = int(mask.sum())

    exclusions = []
    for var in variables:
        s = df[var]
        before = mask.copy()
        notna = s.notna()
        mask &= notna
        n_sysmis = int((before & ~notna).sum())
        if n_sysmis:
            exclusions.append({"variable": var, "reason": "system missing", "n": n_sysmis})

        if not keep_declared_missing:
            declared = ds.is_declared_missing(var, s)
            n_decl = int((mask & declared).sum())
            if n_decl:
                exclusions.append({"variable": var, "reason": "declared missing in SPSS file", "n": n_decl})
            mask &= ~declared

        if drop_dk_na:
            dk_codes = [k for k, v in ds.labels_for(var).items() if is_dk_na_label(v)]
            if dk_codes:
                hit = s.isin(dk_codes)
                n_dk = int((mask & hit).sum())
                if n_dk:
                    exclusions.append(
                        {"variable": var, "reason": "don't know / no answer",
                         "codes": dk_codes, "labels": [ds.labels_for(var)[c] for c in dk_codes], "n": n_dk}
                    )
                mask &= ~hit

        codes = resolved_excludes.get(var)
        if codes:
            hit = s.isin(codes)
            n_ex = int((mask & hit).sum())
            if n_ex:
                exclusions.append({"variable": var, "reason": "excluded by request",
                                   "codes": [format_code(c) for c in codes], "n": n_ex})
            mask &= ~hit

    if exclusions:
        method["excluded"] = exclusions
    method["dk_na_dropped"] = drop_dk_na
    method["declared_missing_kept"] = keep_declared_missing

    data = df.loc[mask, variables]
    if weight_var:
        w = pd.to_numeric(df.loc[mask, weight_var], errors="coerce")
        bad = w.isna() | (w < 0)
        if bad.any():
            method["rows_with_invalid_weight_dropped"] = int(bad.sum())
            data = data.loc[~bad]
            w = w.loc[~bad]
    else:
        w = pd.Series(1.0, index=data.index)

    if data.empty:
        raise AnalysisError("No cases remain after filters and exclusions.")

    method["base_unweighted"] = int(len(data))
    method["base_weighted"] = round(float(w.sum()), 2)
    if weight_var:
        method["note"] = "Percentages are weighted; bases are reported unweighted and weighted."
    design = ds.design_variables()
    if design:
        method["design_variables_in_file"] = design
        method["design_note"] = (
            "The file has sampling design variables. Tests and standard errors here ignore them; "
            "the ceo_svy_* tools of the ceo-stats server use them."
        )
    return Prepared(data=data, weight=w, weight_var=weight_var, method=method)


def _label(ds: Dataset, var: str, code: Any) -> str | None:
    return ds.labels_for(var).get(format_code(code))


def _sorted_codes(values: pd.Index | list[Any], ds: Dataset, var: str) -> list[Any]:
    labelled = list(ds.labels_for(var).keys())
    present = [format_code(v) for v in values]
    ordered = [c for c in labelled if c in present]
    rest = sorted((c for c in present if c not in ordered), key=lambda x: (isinstance(x, str), x))
    return ordered + rest


def frequencies(ds: Dataset, variable: str, **kw: Any) -> dict[str, Any]:
    var = _require(ds, variable, "row")
    p = prepare(ds, [var], **kw)
    s = p.data[var].map(format_code)
    wsum = p.weight.groupby(s).sum()
    nsum = s.value_counts()
    total = float(wsum.sum())
    rows = []
    for code in _sorted_codes(list(wsum.index), ds, var):
        rows.append(
            {
                "code": code,
                "label": _label(ds, var, code),
                "percent": round(100 * float(wsum.get(code, 0.0)) / total, 2),
                "n_unweighted": int(nsum.get(code, 0)),
                "n_weighted": round(float(wsum.get(code, 0.0)), 2),
            }
        )
    return {
        "variable": {"name": var, "label": ds.variable_labels.get(var)},
        "rows": rows,
        "method": p.method,
    }


def crosstab(
    ds: Dataset,
    row: str,
    column: str,
    percent: Literal["column", "row", "total", "none"] = "column",
    **kw: Any,
) -> dict[str, Any]:
    rvar = _require(ds, row, "row")
    cvar = _require(ds, column, "column")
    if rvar == cvar:
        raise AnalysisError("Row and column variables must be different.")
    p = prepare(ds, [rvar, cvar], **kw)
    r = p.data[rvar].map(format_code)
    c = p.data[cvar].map(format_code)
    wtab = p.weight.groupby([r, c]).sum().unstack(fill_value=0.0)
    ntab = pd.crosstab(r, c)
    rcodes = _sorted_codes(list(wtab.index), ds, rvar)
    ccodes = _sorted_codes(list(wtab.columns), ds, cvar)
    wtab = wtab.reindex(index=rcodes, columns=ccodes, fill_value=0.0)
    ntab = ntab.reindex(index=rcodes, columns=ccodes, fill_value=0)

    if percent == "column":
        pct = wtab.div(wtab.sum(axis=0), axis=1) * 100
    elif percent == "row":
        pct = wtab.div(wtab.sum(axis=1), axis=0) * 100
    elif percent == "total":
        pct = wtab / wtab.values.sum() * 100
    else:
        pct = None

    cells = []
    for rc in rcodes:
        row_out: dict[str, Any] = {"code": rc, "label": _label(ds, rvar, rc), "cells": []}
        for cc in ccodes:
            cell = {
                "column_code": cc,
                "n_unweighted": int(ntab.loc[rc, cc]),
                "n_weighted": round(float(wtab.loc[rc, cc]), 2),
            }
            if pct is not None:
                val = pct.loc[rc, cc]
                cell["percent"] = None if pd.isna(val) else round(float(val), 2)
            row_out["cells"].append(cell)
        cells.append(row_out)

    columns = [
        {
            "code": cc,
            "label": _label(ds, cvar, cc),
            "base_unweighted": int(ntab[cc].sum()),
            "base_weighted": round(float(wtab[cc].sum()), 2),
        }
        for cc in ccodes
    ]
    out = {
        "row_variable": {"name": rvar, "label": ds.variable_labels.get(rvar)},
        "column_variable": {"name": cvar, "label": ds.variable_labels.get(cvar)},
        "percentages": percent,
        "columns": columns,
        "rows": cells,
        "method": p.method,
    }
    if min(len(rcodes), len(ccodes)) > 1:
        out["association"] = _chi2(ntab, wtab, p.weight)
    return out


def _chi2(ntab: pd.DataFrame, wtab: pd.DataFrame, weight: pd.Series) -> dict[str, Any]:
    """Pearson chi-square and Cramer's V on the weighted table, rescaled to the unweighted n.

    This is the usual "normalised weights" approximation; it is not a
    design-based test.
    """
    n = float(ntab.values.sum())
    obs = wtab.values / wtab.values.sum() * n
    expected = np.outer(obs.sum(axis=1), obs.sum(axis=0)) / n
    with np.errstate(divide="ignore", invalid="ignore"):
        chi2 = float(np.nansum((obs - expected) ** 2 / np.where(expected == 0, np.nan, expected)))
    k = min(obs.shape) - 1
    df = (obs.shape[0] - 1) * (obs.shape[1] - 1)
    p_value = _chi2_sf(chi2, df) if df > 0 else None
    return {
        "chi2": round(chi2, 3),
        "df": int(df),
        "p_value": None if p_value is None else float(f"{p_value:.4g}"),
        "cramers_v": round((chi2 / (n * k)) ** 0.5, 4) if k > 0 else None,
        "note": "Weights normalised to the unweighted n; not a design-based test.",
    }


def _chi2_sf(x: float, k: int) -> float:
    """Survival function of the chi-square distribution (regularised upper gamma)."""
    from math import exp, lgamma, log

    if x <= 0:
        return 1.0
    a, z = k / 2.0, x / 2.0
    if z < a + 1:
        # Series for the lower incomplete gamma.
        term = 1.0 / a
        total = term
        n = 1
        while abs(term) > 1e-14 * abs(total) and n < 10000:
            term *= z / (a + n)
            total += term
            n += 1
        lower = total * exp(-z + a * log(z) - lgamma(a))
        return max(0.0, 1.0 - lower)
    # Continued fraction for the upper incomplete gamma (Lentz).
    tiny = 1e-300
    b = z + 1.0 - a
    c = 1.0 / tiny
    d = 1.0 / b
    h = d
    for i in range(1, 10000):
        an = -i * (i - a)
        b += 2.0
        d = an * d + b
        d = tiny if abs(d) < tiny else d
        c = b + an / c
        c = tiny if abs(c) < tiny else c
        d = 1.0 / d
        delta = d * c
        h *= delta
        if abs(delta - 1.0) < 1e-14:
            break
    return min(1.0, exp(-z + a * log(z) - lgamma(a)) * h)


def _wstats(x: pd.Series, w: pd.Series) -> dict[str, Any]:
    x = x.astype(float)
    wsum = float(w.sum())
    mean = float((x * w).sum() / wsum)
    var = float((w * (x - mean) ** 2).sum() / wsum)
    neff = wsum**2 / float((w**2).sum()) if wsum > 0 else 0.0
    se = (var / neff) ** 0.5 if neff > 1 else None
    return {
        "mean": round(mean, 4),
        "sd": round(var**0.5, 4),
        "se_approx": None if se is None else round(se, 4),
        "n_unweighted": int(len(x)),
        "n_weighted": round(wsum, 2),
        "n_effective": round(neff, 1),
    }


def summarize(ds: Dataset, variable: str, by: str | None = None, **kw: Any) -> dict[str, Any]:
    var = _require(ds, variable, "summary")
    if not pd.api.types.is_numeric_dtype(ds.column(var)):
        raise AnalysisError(f"Variable '{var}' is not numeric.")
    gvar = _require(ds, by, "grouping") if by else None
    vars_ = [var] + ([gvar] if gvar else [])
    kw.setdefault("drop_dk_na", True)
    p = prepare(ds, vars_, **kw)
    out: dict[str, Any] = {
        "variable": {"name": var, "label": ds.variable_labels.get(var)},
        "overall": _wstats(p.data[var], p.weight),
    }
    if gvar:
        g = p.data[gvar].map(format_code)
        groups = []
        for code in _sorted_codes(list(g.unique()), ds, gvar):
            idx = g == code
            groups.append({"code": code, "label": _label(ds, gvar, code), **_wstats(p.data.loc[idx, var], p.weight[idx])})
        out["by"] = {"name": gvar, "label": ds.variable_labels.get(gvar)}
        out["groups"] = groups
    labelled = ds.labels_for(var)
    if labelled:
        out["warning"] = (
            "This variable has value labels. Check that codes such as 'no ho sap' or "
            "'no contesta' are excluded (drop_dk_na=true or exclude_codes) before interpreting means."
        )
    p.method["standard_errors"] = (
        "se_approx uses the Kish effective sample size and ignores stratification and clustering."
    )
    out["method"] = p.method
    return out


# Merged files identify each wave by its REO number; these variables, when
# present, describe the wave.
WAVE_VARIABLE = "REO"
WAVE_INFO = ("BOP_NUM", "ANY", "MES")


def trend(ds: Dataset, variable: str, wave: str | None = None, **kw: Any) -> dict[str, Any]:
    """Weighted distribution of one variable in each wave of a merged file."""
    var = _require(ds, variable, "row")
    wvar = _require(ds, wave, "wave") if wave else ds.resolve(WAVE_VARIABLE)
    if wvar is None:
        raise AnalysisError(
            "BLOCKED: this file has no wave variable (REO). ceo_trend works on merged datasets "
            "(see ceo_list_merged_datasets); pass wave to use another variable."
        )
    if wvar == var:
        raise AnalysisError("The variable and the wave variable must be different.")
    p = prepare(ds, [var, wvar], **kw)
    info_vars = [v for v in (ds.resolve(x) for x in WAVE_INFO) if v and v != wvar]
    info = ds.frame(info_vars).loc[p.data.index] if info_vars else None
    s = p.data[var].map(format_code)
    g = p.data[wvar].map(format_code)
    codes = _sorted_codes(list(s.unique()), ds, var)

    waves = []
    present = sorted(format_code(w) for w in g.unique())
    for wcode in present:
        idx = g == wcode
        wsum = p.weight[idx].groupby(s[idx]).sum()
        total = float(wsum.sum())
        row: dict[str, Any] = {"wave": wcode}
        for v in info_vars:
            values = info.loc[idx, v].dropna()
            if not values.empty:
                row[v.lower()] = format_code(values.mode().iloc[0])
        row["n_unweighted"] = int(idx.sum())
        row["n_weighted"] = round(float(p.weight[idx].sum()), 2)
        row["percent"] = [round(100 * float(wsum.get(c, 0.0)) / total, 2) for c in codes]
        waves.append(row)

    out: dict[str, Any] = {
        "variable": {"name": var, "label": ds.variable_labels.get(var)},
        "wave_variable": {"name": wvar, "label": ds.variable_labels.get(wvar)},
        "categories": [{"code": c, "label": _label(ds, var, c)} for c in codes],
        "waves": waves,
    }
    without = sorted({format_code(w) for w in ds.column(wvar).dropna().unique()} - set(present))
    if without:
        out["waves_without_data"] = without
        out["waves_without_data_note"] = "The question was not asked, or all answers were excluded, in these waves."
    out["method"] = p.method
    return out
