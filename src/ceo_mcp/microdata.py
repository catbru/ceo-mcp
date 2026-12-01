"""Loading CEO microdata files and exposing their metadata.

SPSS files (.sav) are the preferred source because they carry variable labels,
value labels and declared missing values. CSV files are supported as a fallback
but contain only codes.

SPSS files are read lazily: the metadata come from the file header, and the
values of each column are read the first time an analysis needs them. Merged
files hold over a thousand variables and tens of thousands of cases, and
reading a few columns takes a couple of seconds where reading everything
would take most of a gigabyte of memory.
"""

from __future__ import annotations

import difflib
import re
import threading
import unicodedata
import zipfile
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Callable

import numpy as np
import pandas as pd
import pyreadstat

from .config import CLUSTER_VARIABLES, STRATA_VARIABLES
from .models import MicrodataFile

# Preferred order when a study offers several microdata files.
FORMAT_PREFERENCE = ("sav", "zsav", "zip", "csv", "dta", "xlsx", "xls")

# Candidate weight variables, checked against normalised names (exact match first).
WEIGHT_NAMES = ("pondera", "ponderacio", "ponderador", "pes", "peso", "weight", "wgt", "pond", "factor")
WEIGHT_LABEL_PATTERN = re.compile(r"\b(pondera\w*|ponderacio\w*|weight\w*|pes de|peso)\b")

# Labels that identify "don't know" and "no answer" categories in CEO files.
DK_NA_PATTERN = re.compile(
    r"^\s*("
    r"no ho sap|no sap|no ho se|no ho sabria|no contesta|no contestat|no respon|"
    r"ns\s*/?\s*nc|ns|nc|no sabe|no contesta|ns-nc|dk|na|don.?t know|no answer|refused"
    r")\b"
)


def normalise(text: Any) -> str:
    s = unicodedata.normalize("NFKD", str(text or ""))
    s = "".join(c for c in s if not unicodedata.combining(c))
    return s.lower().strip()


def format_code(value: Any) -> Any:
    if isinstance(value, (float, np.floating)) and float(value).is_integer():
        return int(value)
    if isinstance(value, np.integer):
        return int(value)
    return value


def is_dk_na_label(label: str | None) -> bool:
    return bool(label) and bool(DK_NA_PATTERN.match(normalise(label)))


@dataclass
class Dataset:
    reo: str
    title: str | None
    file: MicrodataFile
    variables: list[str]
    n_rows: int
    variable_labels: dict[str, str | None]
    value_labels: dict[str, dict[Any, str]]
    missing_ranges: dict[str, list[dict[str, Any]]]
    measures: dict[str, str] = field(default_factory=dict)
    string_variables: set[str] = field(default_factory=set)
    notes: list[str] = field(default_factory=list)
    merged: bool = False
    path_mtime: float | None = None
    # Reads the given columns from the file; None when all columns are in memory.
    reader: Callable[[list[str]], pd.DataFrame] | None = None
    loaded: pd.DataFrame = field(default_factory=pd.DataFrame)
    _lock: threading.Lock = field(default_factory=threading.Lock, repr=False)

    # ----------------------------------------------------------------- columns

    def frame(self, columns: list[str]) -> pd.DataFrame:
        """The given columns, reading from the file those not yet in memory."""
        wanted = list(dict.fromkeys(columns))
        with self._lock:
            missing = [c for c in wanted if c not in self.loaded.columns]
            if missing:
                if self.reader is None:
                    raise KeyError(f"Unknown columns: {missing}")
                new = self.reader(missing)
                new.index = pd.RangeIndex(self.n_rows)
                self.loaded = pd.concat([self.loaded, new], axis=1) if len(self.loaded.columns) else new
            return self.loaded[wanted]

    def column(self, name: str) -> pd.Series:
        return self.frame([name])[name]

    def is_numeric(self, var: str) -> bool:
        if var in self.loaded.columns:
            return pd.api.types.is_numeric_dtype(self.loaded[var])
        return var not in self.string_variables

    # --------------------------------------------------------------- variables

    def resolve(self, name: str) -> str | None:
        """Return the actual column name for ``name`` (case-insensitive)."""
        if name in self.variables:
            return name
        lowered = {c.lower(): c for c in self.variables}
        return lowered.get(name.lower())

    def similar_variables(self, name: str, n: int = 8) -> list[str]:
        """Variable names close to ``name``, to suggest when a name is not found."""
        lowered = {c.lower(): c for c in self.variables}
        close = difflib.get_close_matches(name.lower(), list(lowered), n=n, cutoff=0.8)
        prefix = [k for k in lowered if len(name) >= 3 and k.startswith(name.lower())]
        return [lowered[k] for k in dict.fromkeys(close + prefix)][:n]

    def labels_for(self, var: str) -> dict[Any, str]:
        raw = self.value_labels.get(var) or {}
        return {format_code(k): v for k, v in raw.items()}

    def is_declared_missing(self, var: str, series: pd.Series) -> pd.Series:
        mask = pd.Series(False, index=series.index)
        for rng in self.missing_ranges.get(var, []) or []:
            lo, hi = rng.get("lo"), rng.get("hi")
            try:
                mask |= (series >= lo) & (series <= hi)
            except TypeError:
                mask |= series.isin([lo, hi])
        return mask

    def describe_variable(self, var: str, max_labels: int = 60) -> dict[str, Any]:
        s = self.column(var)
        labels = self.labels_for(var)
        info: dict[str, Any] = {
            "name": var,
            "label": self.variable_labels.get(var),
            "measure": self.measures.get(var),
            "dtype": str(s.dtype),
            "n_nonmissing": int(s.notna().sum()),
        }
        if labels:
            items = list(labels.items())
            info["value_labels"] = [
                {"code": k, "label": v, "dk_na": is_dk_na_label(v)} for k, v in items[:max_labels]
            ]
            if len(items) > max_labels:
                info["value_labels_truncated"] = len(items) - max_labels
        elif pd.api.types.is_numeric_dtype(s) and s.notna().any():
            info["range"] = [format_code(s.min()), format_code(s.max())]
            info["n_distinct"] = int(s.nunique())
        if self.missing_ranges.get(var):
            info["declared_missing"] = [
                {"lo": format_code(r.get("lo")), "hi": format_code(r.get("hi"))} for r in self.missing_ranges[var]
            ]
        return info

    def search_variables(self, query: str | None, include_value_labels: bool = False) -> list[dict[str, Any]]:
        terms = [t for t in normalise(query).split() if t] if query else []
        out = []
        for var in self.variables:
            label = self.variable_labels.get(var) or ""
            haystack = normalise(var) + " " + normalise(label)
            if include_value_labels:
                haystack += " " + " ".join(normalise(v) for v in self.labels_for(var).values())
            if all(t in haystack for t in terms):
                out.append(
                    {
                        "name": var,
                        "label": label or None,
                        "n_value_labels": len(self.value_labels.get(var) or {}),
                    }
                )
        return out

    def design_variables(self) -> dict[str, list[str]]:
        """Sampling design variables present in the file, by role."""
        found = {
            "cluster": [v for v in CLUSTER_VARIABLES if v in self.variables],
            "strata": [v for v in STRATA_VARIABLES if v in self.variables],
        }
        return {k: v for k, v in found.items() if v}

    # ------------------------------------------------------------------ weights

    def detect_weight(self) -> str | None:
        numeric = [c for c in self.variables if self.is_numeric(c)]
        by_norm = {normalise(c): c for c in numeric}
        for cand in WEIGHT_NAMES:
            if cand in by_norm and self._plausible_weight(by_norm[cand]):
                return by_norm[cand]
        for c in numeric:
            n = normalise(c)
            if (n.startswith("pondera") or n.startswith("weight") or n.startswith("pes_")) and self._plausible_weight(c):
                return c
        for c in numeric:
            if WEIGHT_LABEL_PATTERN.search(normalise(self.variable_labels.get(c))) and self._plausible_weight(c):
                return c
        return None

    def _plausible_weight(self, var: str) -> bool:
        # Weights are positive, not labelled categories, and average around 1
        # (or around a population expansion factor). Reject obvious IDs.
        if self.value_labels.get(var):
            return False
        s = pd.to_numeric(self.column(var), errors="coerce").dropna()
        if s.empty or (s < 0).any():
            return False
        return s.nunique() > 1 or float(s.iloc[0]) == 1.0


# ---------------------------------------------------------------------- loading


def choose_file(files: list[MicrodataFile], index: int | None = None) -> MicrodataFile:
    if not files:
        raise ValueError("This study has no microdata files in the register.")
    if index is not None:
        if index < 1 or index > len(files):
            raise ValueError(f"file_index must be between 1 and {len(files)}.")
        return files[index - 1]
    ranked = sorted(
        files,
        key=lambda f: FORMAT_PREFERENCE.index(f.format) if f.format in FORMAT_PREFERENCE else 99,
    )
    return ranked[0]


def _extract_zip(path: Path) -> Path:
    target_dir = path.with_suffix("")
    with zipfile.ZipFile(path) as zf:
        members = [m for m in zf.namelist() if not m.endswith("/")]
        ranked = sorted(
            members,
            key=lambda m: next(
                (i for i, ext in enumerate(("sav", "zsav", "csv", "dta")) if m.lower().endswith("." + ext)),
                99,
            ),
        )
        if not ranked or not ranked[0].lower().endswith((".sav", ".zsav", ".csv", ".dta")):
            raise ValueError("The zip archive contains no .sav, .csv or .dta file.")
        member = ranked[0]
        out = target_dir / Path(member).name
        # Guard against path traversal by writing only the base name.
        if not out.exists():
            target_dir.mkdir(parents=True, exist_ok=True)
            with zf.open(member) as src, open(out, "wb") as dst:
                dst.write(src.read())
        return out


def _read_spss_metadata(path: Path) -> tuple[Any, dict[str, Any], list[str]]:
    notes: list[str] = []
    last_exc: Exception | None = None
    for encoding in (None, "LATIN1", "CP1252"):
        kwargs: dict[str, Any] = {"encoding": encoding} if encoding else {}
        try:
            _, meta = pyreadstat.read_sav(str(path), metadataonly=True, user_missing=True, **kwargs)
            if encoding:
                notes.append(f"File read with encoding {encoding}.")
            return meta, kwargs, notes
        except Exception as exc:  # pyreadstat raises several error types
            last_exc = exc
    raise ValueError(f"Could not read SPSS file: {last_exc}")


def _read_csv(path: Path) -> pd.DataFrame:
    last_exc: Exception | None = None
    for encoding in ("utf-8-sig", "latin1"):
        try:
            return pd.read_csv(path, sep=None, engine="python", encoding=encoding)
        except Exception as exc:
            last_exc = exc
    raise ValueError(f"Could not read CSV file: {last_exc}")


def from_frame(reo: str, title: str | None, file: MicrodataFile, df: pd.DataFrame, **meta: Any) -> Dataset:
    """A dataset whose columns are all in memory."""
    df = df.reset_index(drop=True)
    return Dataset(
        reo=reo,
        title=title,
        file=file,
        variables=list(df.columns),
        n_rows=len(df),
        variable_labels=meta.pop("variable_labels", None) or {c: None for c in df.columns},
        value_labels=meta.pop("value_labels", None) or {},
        missing_ranges=meta.pop("missing_ranges", None) or {},
        loaded=df,
        **meta,
    )


def load_dataset(reo: str, title: str | None, file: MicrodataFile, path: Path, merged: bool = False) -> Dataset:
    fmt = file.format
    if fmt == "zip":
        path = _extract_zip(path)
        fmt = path.suffix.lower().lstrip(".")

    if fmt in ("sav", "zsav"):
        meta, kwargs, notes = _read_spss_metadata(path)

        def reader(columns: list[str]) -> pd.DataFrame:
            df, _ = pyreadstat.read_sav(
                str(path), usecols=columns, user_missing=True, apply_value_formats=False, **kwargs
            )
            return df[columns]

        n_rows = meta.number_rows
        if n_rows is None:
            n_rows = len(reader(meta.column_names[:1]))
        types = getattr(meta, "readstat_variable_types", {}) or {}
        return Dataset(
            reo=reo,
            title=title,
            file=file,
            variables=list(meta.column_names),
            n_rows=int(n_rows),
            variable_labels=dict(meta.column_names_to_labels or {}),
            value_labels=dict(meta.variable_value_labels or {}),
            missing_ranges=dict(getattr(meta, "missing_ranges", {}) or {}),
            measures=dict(getattr(meta, "variable_measure", {}) or {}),
            string_variables={c for c, t in types.items() if t == "string"},
            notes=notes,
            merged=merged,
            path_mtime=path.stat().st_mtime,
            reader=reader,
        )
    if fmt == "dta":
        df, meta = pyreadstat.read_dta(str(path), apply_value_formats=False)
        return from_frame(
            reo, title, file, df,
            variable_labels=dict(meta.column_names_to_labels or {}),
            value_labels=dict(meta.variable_value_labels or {}),
            merged=merged, path_mtime=path.stat().st_mtime,
        )
    if fmt == "csv":
        return from_frame(
            reo, title, file, _read_csv(path),
            notes=["CSV file: no variable labels, value labels or declared missing values are available."],
            merged=merged, path_mtime=path.stat().st_mtime,
        )
    raise ValueError(
        f"Microdata format '{fmt}' is not supported. Use file_index to choose a .sav or .csv file if one exists."
    )
