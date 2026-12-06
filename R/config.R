# Endpoints, catalogues and settings. Every setting can be overridden with an
# environment variable, so that the server can be configured from an MCP
# client's JSON configuration block.

REGISTRY_DOMAIN <- "analisi.transparenciacatalunya.cat"
REGISTRY_DATASET_ID <- "m5mb-xt5e"
REGISTRY_RESOURCE_URL <- paste0("https://", REGISTRY_DOMAIN, "/resource/", REGISTRY_DATASET_ID, ".json")
REGISTRY_PUBLIC_URL <- paste0(
  "https://", REGISTRY_DOMAIN, "/Sector-P-blic/",
  "Registre-d-Estudis-d-Opini-REO-del-Centre-d-Estudi/", REGISTRY_DATASET_ID
)
DOCUMENTS_HOST <- "documents.dadesobertes.gencat.cat"

# Document fields exposed by the register, in display order.
DOCUMENT_FIELDS <- c(
  "fitxa_tecnica", paste0("questionari_", 1:4), paste0("guio_", 1:2),
  paste0("informe_resultats_", 1:3), paste0("taules_estadistiques_", 1:2),
  paste0("altres_documents_", 1:3)
)
MICRODATA_FIELDS <- paste0("microdades_", 1:5)

# Preferred order when a study offers several microdata files.
FORMAT_PREFERENCE <- c("sav", "zsav", "zip", "dta", "csv")

# Merged ("acumulades") microdata: several waves of a series in one file,
# published outside the register and updated as waves are added. Each record
# keeps the REO number of its wave in the variable REO.
MERGED_PAGE_URL <- "https://web.gencat.cat/ca/generalitat/dades-indicadors/centre-estudis-opinio/microdades"
MERGED_FILES_BASE <- paste0("https://", DOCUMENTS_HOST, "/ceo/docs/microdades_anonimitzades_")
MERGED_DATASETS <- list(
  bop_presencial = c(title = "Baròmetre d'Opinió Política, enquestes presencials (acumulat)", coverage = "Waves since April 2014"),
  bop_telefonica = c(title = "Baròmetre d'Opinió Política, enquestes telefòniques (acumulat)", coverage = "Waves from July 2006 to November 2013"),
  context = c(title = "Enquestes de context (acumulat)", coverage = "Context surveys"),
  vdg_telefonica = c(title = "Valoració del Govern, enquestes telefòniques (acumulat)", coverage = "Telephone waves"),
  vdg_presencial = c(title = "Valoració del Govern, enquestes presencials (acumulat)", coverage = "Face-to-face waves"),
  vdg_autoadministrada = c(title = "Valoració del Govern, enquestes autoadministrades (acumulat)", coverage = "Self-administered waves"),
  debats = c(title = "Debats (acumulat)", coverage = "Debats series"),
  longitudinal = c(title = "Enquesta longitudinal (acumulat)", coverage = "Panel waves")
)

# Sampling design variables, by priority. In the face-to-face Baròmetres the
# primary sampling unit is the census section and the strata group sections by
# political similarity (CLUSTER_24 or CLUSTER_21, despite the name).
CLUSTER_VARIABLES <- c("SECCIO_TEORICA", "ID_RUTA")
STRATA_VARIABLES <- c("CLUSTER_24", "CLUSTER_21")

setting <- function(name, default) {
  value <- Sys.getenv(name)
  if (!nzchar(value)) {
    return(default)
  }
  if (is.numeric(default)) as.numeric(value) else value
}

cache_dir <- function() {
  dir <- setting("CEO_MCP_CACHE_DIR", "")
  if (nzchar(dir)) {
    return(path.expand(dir))
  }
  base <- setting("XDG_CACHE_HOME", "")
  if (!nzchar(base)) {
    # On Windows R's "~" is Documents; the cache lives in the user profile.
    home <- if (.Platform$OS.type == "windows") Sys.getenv("USERPROFILE") else path.expand("~")
    base <- file.path(home, ".cache")
  }
  file.path(base, "ceo-mcp")
}

http_timeout <- function() setting("CEO_MCP_HTTP_TIMEOUT", 60)
download_timeout <- function() setting("CEO_MCP_DOWNLOAD_TIMEOUT", 300)
registry_ttl <- function() setting("CEO_MCP_REGISTRY_TTL", 3600)
merged_refresh <- function() setting("CEO_MCP_MERGED_REFRESH", 86400)
# The question catalogue built weekly by the questions-catalogue workflow;
# "none" turns it off and leaves only the catalogue built with update_questions().
QUESTIONS_RELEASE_URL <- "https://github.com/jordi-munoz/ceo-mcp/releases/download/questions-catalogue/questions.json.gz"
questions_url <- function() setting("CEO_MCP_QUESTIONS_URL", QUESTIONS_RELEASE_URL)
questions_refresh <- function() setting("CEO_MCP_QUESTIONS_REFRESH", 86400)
max_datasets <- function() max(1L, as.integer(setting("CEO_MCP_MAX_DATASETS", 4)))
max_download_bytes <- function() setting("CEO_MCP_MAX_DOWNLOAD_MB", 500) * 1024^2
socrata_token <- function() setting("SOCRATA_APP_TOKEN", "")
