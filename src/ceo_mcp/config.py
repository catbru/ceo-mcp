"""Configuration for the CEO MCP server.

All settings can be overridden with environment variables so that the server
can be configured from an MCP client's JSON configuration block.
"""

from __future__ import annotations

import os
from dataclasses import dataclass, field
from pathlib import Path

REGISTRY_DOMAIN = "analisi.transparenciacatalunya.cat"
REGISTRY_DATASET_ID = "m5mb-xt5e"
REGISTRY_RESOURCE_URL = f"https://{REGISTRY_DOMAIN}/resource/{REGISTRY_DATASET_ID}.json"
REGISTRY_PUBLIC_URL = (
    f"https://{REGISTRY_DOMAIN}/Sector-P-blic/"
    "Registre-d-Estudis-d-Opini-REO-del-Centre-d-Estudi/"
    f"{REGISTRY_DATASET_ID}"
)
DOCUMENTS_HOST = "documents.dadesobertes.gencat.cat"

# Document fields exposed by the registry, in display order.
DOCUMENT_FIELDS: tuple[str, ...] = (
    "fitxa_tecnica",
    "questionari_1",
    "questionari_2",
    "questionari_3",
    "questionari_4",
    "guio_1",
    "guio_2",
    "informe_resultats_1",
    "informe_resultats_2",
    "informe_resultats_3",
    "taules_estadistiques_1",
    "taules_estadistiques_2",
    "altres_documents_1",
    "altres_documents_2",
    "altres_documents_3",
)
MICRODATA_FIELDS: tuple[str, ...] = tuple(f"microdades_{i}" for i in range(1, 6))

# Merged ("acumulades") microdata: several waves of a series in one file, published
# outside the register and updated as new waves are added. Each record keeps the
# REO number of its wave.
MERGED_PAGE_URL = "https://web.gencat.cat/ca/generalitat/dades-indicadors/centre-estudis-opinio/microdades"
MERGED_FILES_BASE = f"https://{DOCUMENTS_HOST}/ceo/docs/microdades_anonimitzades_"
MERGED_DATASETS: dict[str, dict[str, str]] = {
    "bop_presencial": {
        "title": "Baròmetre d'Opinió Política, enquestes presencials (acumulat)",
        "coverage": "Waves since April 2014",
    },
    "bop_telefonica": {
        "title": "Baròmetre d'Opinió Política, enquestes telefòniques (acumulat)",
        "coverage": "Waves from July 2006 to November 2013",
    },
    "context": {
        "title": "Enquestes de context (acumulat)",
        "coverage": "Context surveys",
    },
    "vdg_telefonica": {
        "title": "Valoració del Govern, enquestes telefòniques (acumulat)",
        "coverage": "Telephone waves",
    },
    "vdg_presencial": {
        "title": "Valoració del Govern, enquestes presencials (acumulat)",
        "coverage": "Face-to-face waves",
    },
    "vdg_autoadministrada": {
        "title": "Valoració del Govern, enquestes autoadministrades (acumulat)",
        "coverage": "Self-administered waves",
    },
    "debats": {
        "title": "Debats (acumulat)",
        "coverage": "Debats series",
    },
    "longitudinal": {
        "title": "Enquesta longitudinal (acumulat)",
        "coverage": "Panel waves",
    },
}

# Sampling design variables, by priority. In the face-to-face Baròmetres the
# primary sampling unit is the census section and the strata group sections by
# political similarity (CLUSTER_24 or CLUSTER_21, despite the name).
CLUSTER_VARIABLES: tuple[str, ...] = ("SECCIO_TEORICA", "ID_RUTA")
STRATA_VARIABLES: tuple[str, ...] = ("CLUSTER_24", "CLUSTER_21")


def _default_cache_dir() -> Path:
    base = os.environ.get("XDG_CACHE_HOME") or os.path.join(Path.home(), ".cache")
    return Path(base) / "ceo-mcp"


@dataclass(frozen=True)
class Settings:
    cache_dir: Path = field(default_factory=_default_cache_dir)
    http_timeout: float = 60.0
    download_timeout: float = 300.0
    registry_ttl_seconds: int = 3600
    merged_refresh_seconds: int = 86400
    max_loaded_datasets: int = 4
    max_download_bytes: int = 500 * 1024 * 1024
    socrata_app_token: str | None = None
    user_agent: str = "ceo-mcp/0.1 (+https://github.com)"

    @classmethod
    def from_env(cls) -> "Settings":
        return cls(
            cache_dir=Path(os.environ["CEO_MCP_CACHE_DIR"]).expanduser()
            if os.environ.get("CEO_MCP_CACHE_DIR")
            else _default_cache_dir(),
            http_timeout=float(os.environ.get("CEO_MCP_HTTP_TIMEOUT", 60)),
            download_timeout=float(os.environ.get("CEO_MCP_DOWNLOAD_TIMEOUT", 300)),
            registry_ttl_seconds=int(os.environ.get("CEO_MCP_REGISTRY_TTL", 3600)),
            merged_refresh_seconds=int(os.environ.get("CEO_MCP_MERGED_REFRESH", 86400)),
            max_loaded_datasets=int(os.environ.get("CEO_MCP_MAX_DATASETS", 4)),
            max_download_bytes=int(os.environ.get("CEO_MCP_MAX_DOWNLOAD_MB", 500)) * 1024 * 1024,
            socrata_app_token=os.environ.get("SOCRATA_APP_TOKEN") or None,
        )
