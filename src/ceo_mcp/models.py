"""Normalised representations of register records."""

from __future__ import annotations

from dataclasses import asdict, dataclass, field
from typing import Any
from urllib.parse import urlparse

from .config import DOCUMENT_FIELDS, MICRODATA_FIELDS, REGISTRY_PUBLIC_URL


def _clean(value: Any) -> Any:
    if value is None:
        return None
    if isinstance(value, str):
        v = value.strip()
        return None if v in {"", "NA", "N/A", "nan"} else v
    return value


def _date(value: Any) -> str | None:
    v = _clean(value)
    if not v:
        return None
    return str(v)[:10]


def _number(value: Any) -> float | None:
    v = _clean(value)
    if v is None:
        return None
    try:
        f = float(v)
    except (TypeError, ValueError):
        return None
    return int(f) if f.is_integer() else f


def _url(value: Any) -> str | None:
    if isinstance(value, dict):
        value = value.get("url")
    return _clean(value)


def file_format(url: str) -> str:
    path = urlparse(url).path.lower()
    for ext in (".sav", ".zsav", ".csv", ".xlsx", ".xls", ".zip", ".dta", ".pdf"):
        if path.endswith(ext):
            return ext.lstrip(".")
    return path.rsplit(".", 1)[-1] if "." in path else "unknown"


@dataclass
class MicrodataFile:
    field: str
    url: str
    format: str


@dataclass
class Study:
    reo: str
    title: str | None
    collection: str | None
    methodology: str | None
    collection_mode: str | None
    territory: str | None
    promoter: str | None
    executor: str | None
    promoter_link_to_ceo: str | None
    fieldwork: str | None
    fieldwork_start: str | None
    fieldwork_end: str | None
    universe: str | None
    sample: str | None
    sample_size_quantitative: float | None
    sample_size_qualitative: float | None
    sampling_error: str | None
    sampling_error_numeric: float | None
    cost: float | None
    objectives: str | None
    summary: str | None
    descriptors: str | None
    year_registered: str | None
    date_registered: str | None
    documents: dict[str, str] = field(default_factory=dict)
    microdata: list[MicrodataFile] = field(default_factory=list)

    @classmethod
    def from_record(cls, r: dict[str, Any]) -> "Study":
        documents = {f: u for f in DOCUMENT_FIELDS if (u := _url(r.get(f)))}
        microdata = [
            MicrodataFile(field=f, url=u, format=file_format(u))
            for f in MICRODATA_FIELDS
            if (u := _url(r.get(f)))
        ]
        return cls(
            reo=str(r.get("reo", "")).strip(),
            title=_clean(r.get("t_tol_estudi")),
            collection=_clean(r.get("colleccio_estudi")),
            methodology=_clean(r.get("metodologia_enquesta")),
            collection_mode=_clean(r.get("m_tode_de_recollida_de_dades")),
            territory=_clean(r.get("mbit_territorial")),
            promoter=_clean(r.get("promotors_estudi")),
            executor=_clean(r.get("executors_estudi")),
            promoter_link_to_ceo=_clean(r.get("tipus_estudi_segons_promotor")),
            fieldwork=_clean(r.get("data_de_treball_de_camp")),
            fieldwork_start=_date(r.get("dia_inici_treball_de_camp")),
            fieldwork_end=_date(r.get("dia_final_treball_de_camp")),
            universe=_clean(r.get("univers")),
            sample=_clean(r.get("mostra")),
            sample_size_quantitative=_number(r.get("mostra_estudis_quantitatius")),
            sample_size_qualitative=_number(r.get("mostra_estudis_qualitatius")),
            sampling_error=_clean(r.get("error_mostral")),
            sampling_error_numeric=_number(r.get("error_mostral_numeric")),
            cost=_number(r.get("cost")),
            objectives=_clean(r.get("objectius")),
            summary=_clean(r.get("resum")),
            descriptors=_clean(r.get("descriptors")),
            year_registered=_clean(r.get("any_d_entrada_al_reo")),
            date_registered=_date(r.get("data_d_alta_al_reo")),
            documents=documents,
            microdata=microdata,
        )

    @property
    def has_microdata(self) -> bool:
        return bool(self.microdata)

    def summary_row(self) -> dict[str, Any]:
        """Compact representation for search results."""
        return {
            "reo": self.reo,
            "title": self.title,
            "collection": self.collection,
            "fieldwork_start": self.fieldwork_start,
            "fieldwork_end": self.fieldwork_end,
            "fieldwork": self.fieldwork if not self.fieldwork_start else None,
            "methodology": self.methodology,
            "collection_mode": self.collection_mode,
            "sample_size": self.sample_size_quantitative,
            "descriptors": self.descriptors,
            "has_microdata": self.has_microdata,
        }

    def to_dict(self) -> dict[str, Any]:
        d = asdict(self)
        d["has_microdata"] = self.has_microdata
        d["source"] = {
            "register": "Registre d'Estudis d'Opinió (REO), Centre d'Estudis d'Opinió",
            "dataset_url": REGISTRY_PUBLIC_URL,
            "reo": self.reo,
        }
        return d
