# The REO register (Socrata SODA API), study records and file downloads.

.register <- new.env(parent = emptyenv())
.register$queries <- list()

blocked <- function(fmt, ...) {
  msg <- paste0("BLOCKED: ", sprintf(fmt, ...))
  stop(structure(class = c("ceo_blocked", "error", "condition"), list(message = msg, call = NULL)))
}

soql_literal <- function(value) paste0("'", gsub("'", "''", as.character(value), fixed = TRUE), "'")

# Register queries are cached in memory: the register changes rarely, but
# should not be frozen for the lifetime of the server.
register_query <- function(query) {
  key <- jsonlite::toJSON(query[order(names(query))], auto_unbox = TRUE)
  hit <- .register$queries[[key]]
  if (!is.null(hit) && hit$expires > Sys.time()) {
    return(hit$value)
  }
  value <- http_get_json(REGISTRY_RESOURCE_URL, query)
  if (!is.list(value)) {
    stop("Unexpected response from the REO register.", call. = FALSE)
  }
  .register$queries[[key]] <- list(value = value, expires = Sys.time() + registry_ttl())
  value
}

merged_id <- function(source) {
  key <- gsub("[- ]", "_", normalise_text(source))
  key <- sub("^(acumulat|acumulada|merged)_", "", key)
  # Series added to the open-data catalogue after this version are known once it has been read.
  known <- c(names(MERGED_DATASETS), names(.register$merged$value))
  if (key %in% known) key else NULL
}

normalise_reo <- function(reo) {
  s <- trimws(sub("^REO", "", toupper(trimws(as.character(reo)))))
  s <- sub("^0+", "", s)
  if (!nzchar(s)) s <- "0"
  if (!grepl("^[0-9]+$", s)) {
    blocked(
      "'%s' is not a valid REO number or merged dataset. Use ceo_search_studies to find studies, or ceo_list_merged_datasets for merged files.",
      reo
    )
  }
  s
}

# --------------------------------------------------------------- study records

clean <- function(value) {
  if (is.null(value)) {
    return(NULL)
  }
  if (is.list(value)) value <- value$url
  if (is.null(value)) {
    return(NULL)
  }
  value <- trim(as.character(value))
  if (value %in% c("", "NA", "N/A", "nan")) NULL else value
}

# trimws() is slow on long texts; PCRE is not.
trim <- function(x) gsub("^\\s+|\\s+$", "", x, perl = TRUE)

as_date <- function(value) {
  v <- clean(value)
  if (is.null(v)) NULL else substr(v, 1, 10)
}

as_number <- function(value) {
  v <- suppressWarnings(as.numeric(clean(value)))
  if (!length(v) || is.na(v)) NULL else v
}

file_format <- function(url) tolower(tools::file_ext(sub("[?#].*$", "", url)))

# A register record, normalised and with its documents and microdata files.
study_from_record <- function(r) {
  documents <- Filter(Negate(is.null), stats::setNames(lapply(DOCUMENT_FIELDS, function(f) clean(r[[f]])), DOCUMENT_FIELDS))
  microdata <- Filter(Negate(is.null), lapply(MICRODATA_FIELDS, function(f) {
    url <- clean(r[[f]])
    if (is.null(url)) NULL else list(field = f, url = url, format = file_format(url))
  }))
  list(
    reo = trimws(as.character(r$reo)),
    title = clean(r$t_tol_estudi),
    collection = clean(r$colleccio_estudi),
    methodology = clean(r$metodologia_enquesta),
    collection_mode = clean(r$m_tode_de_recollida_de_dades),
    territory = clean(r$mbit_territorial),
    promoter = clean(r$promotors_estudi),
    executor = clean(r$executors_estudi),
    promoter_link_to_ceo = clean(r$tipus_estudi_segons_promotor),
    fieldwork = clean(r$data_de_treball_de_camp),
    fieldwork_start = as_date(r$dia_inici_treball_de_camp),
    fieldwork_end = as_date(r$dia_final_treball_de_camp),
    universe = clean(r$univers),
    sample = clean(r$mostra),
    sample_size_quantitative = as_number(r$mostra_estudis_quantitatius),
    sample_size_qualitative = as_number(r$mostra_estudis_qualitatius),
    sampling_error = clean(r$error_mostral),
    sampling_error_numeric = as_number(r$error_mostral_numeric),
    cost = as_number(r$cost),
    objectives = clean(r$objectius),
    summary = clean(r$resum),
    descriptors = clean(r$descriptors),
    year_registered = clean(r$any_d_entrada_al_reo),
    date_registered = as_date(r$data_d_alta_al_reo),
    documents = documents,
    microdata = microdata,
    has_microdata = length(microdata) > 0
  )
}

summary_row <- function(s) {
  list(
    reo = s$reo, title = s$title, collection = s$collection,
    fieldwork_start = s$fieldwork_start, fieldwork_end = s$fieldwork_end,
    fieldwork = if (is.null(s$fieldwork_start)) s$fieldwork,
    methodology = s$methodology, collection_mode = s$collection_mode,
    sample_size = s$sample_size_quantitative, descriptors = s$descriptors,
    has_microdata = s$has_microdata
  )
}

get_study <- function(reo) {
  if (!is.null(merged_id(reo))) {
    blocked(
      "'%s' is a merged dataset, not a study in the register. Use ceo_list_merged_datasets to describe it; its waves keep their REO numbers in the variable REO.",
      reo
    )
  }
  reo <- normalise_reo(reo)
  rows <- register_query(list(`$where` = paste("reo =", soql_literal(reo)), `$limit` = 1))
  if (!length(rows)) {
    blocked("REO %s is not in the register. Use ceo_search_studies to find studies.", reo)
  }
  study_from_record(rows[[1]])
}

# ---------------------------------------------------------------------- search

# Collections in the register, matched without regard to accents or case.
KNOWN_COLLECTIONS <- c(
  "Baròmetres", "Òmnibus", "Sociopolítics", "Informes", "Valoracions del Govern", "Debats",
  "Valors", "Metodològic", "Longitudinals", "Resta d'estudis de la Generalitat"
)
COLLECTION_ALIASES <- c(
  bop = "Baròmetres", barometre = "Baròmetres", barometer = "Baròmetres", omnibus = "Òmnibus",
  sociopolitic = "Sociopolítics", panel = "Longitudinals", longitudinal = "Longitudinals",
  metodologic = "Metodològic", methodological = "Metodològic",
  resta = "Resta d'estudis de la Generalitat", other = "Resta d'estudis de la Generalitat"
)
SEARCH_FIELDS <- paste(
  "reo,t_tol_estudi,colleccio_estudi,dia_inici_treball_de_camp,dia_final_treball_de_camp,",
  "data_de_treball_de_camp,metodologia_enquesta,m_tode_de_recollida_de_dades,",
  "mostra_estudis_quantitatius,descriptors,microdades_1",
  sep = ""
)

match_collection <- function(value) {
  n <- normalise_text(value)
  for (alias in names(COLLECTION_ALIASES)) {
    if (startsWith(n, alias)) {
      return(COLLECTION_ALIASES[[alias]])
    }
  }
  for (c in KNOWN_COLLECTIONS) {
    nc <- normalise_text(c)
    if (startsWith(nc, n) || grepl(n, nc, fixed = TRUE)) {
      return(c)
    }
  }
  NULL
}

build_search_query <- function(query = NULL, collection = NULL, descriptor = NULL, year_from = NULL,
                               year_to = NULL, methodology = NULL, has_microdata = NULL,
                               ceo_own_only = FALSE, promoter = NULL) {
  where <- character()
  like <- function(field, value) paste0("upper(", field, ") like ", soql_literal(paste0("%", toupper(value), "%")))
  if (!is.null(collection)) {
    matched <- match_collection(collection)
    where <- c(where, if (!is.null(matched)) paste("colleccio_estudi =", soql_literal(matched)) else like("colleccio_estudi", collection))
  }
  if (isTRUE(ceo_own_only)) {
    own <- KNOWN_COLLECTIONS[!startsWith(KNOWN_COLLECTIONS, "Resta")]
    where <- c(where, paste0("colleccio_estudi in (", paste(vapply(own, soql_literal, ""), collapse = ", "), ")"))
  }
  if (!is.null(descriptor)) where <- c(where, like("descriptors", descriptor))
  if (!is.null(promoter)) where <- c(where, like("promotors_estudi", promoter))
  if (!is.null(methodology)) {
    m <- normalise_text(methodology)
    m <- c(quantitative = "quantitativa", qualitative = "qualitativa", mixed = "mixta")[m] %|na|% m
    where <- c(where, paste("metodologia_enquesta =", soql_literal(m)))
  }
  if (isTRUE(has_microdata)) where <- c(where, "microdades_1 IS NOT NULL")
  if (isFALSE(has_microdata)) where <- c(where, "microdades_1 IS NULL")
  date_bound <- function(year, op) {
    d <- soql_literal(sprintf("%04d-01-01T00:00:00", as.integer(year)))
    sprintf("(dia_inici_treball_de_camp %s %s OR (dia_inici_treball_de_camp IS NULL AND data_d_alta_al_reo %s %s))", op, d, op, d)
  }
  if (!is.null(year_from)) where <- c(where, date_bound(year_from, ">="))
  if (!is.null(year_to)) where <- c(where, date_bound(as.integer(year_to) + 1, "<"))
  out <- list()
  if (length(where)) out$`$where` <- paste(where, collapse = " AND ")
  if (!is.null(query)) out$`$q` <- query
  out
}

`%|na|%` <- function(a, b) if (is.na(a)) b else unname(a)

# ------------------------------------------------------------------- downloads

# Same file names as the Python server used, so existing caches stay valid.
cache_path <- function(url) {
  path <- sub("[?#].*$", "", sub("^https?://[^/]+", "", url))
  name <- basename(utils::URLdecode(path))
  if (!nzchar(name)) name <- "file"
  digest <- substr(digest::digest(url, algo = "sha1", serialize = FALSE), 1, 10)
  file.path(cache_dir(), "files", paste0(digest, "_", name))
}

meta_path <- function(path) paste0(path, ".meta.json")

write_meta <- function(path, version) {
  meta <- c(version, list(checked_at = as.numeric(Sys.time())))
  writeLines(jsonlite::toJSON(meta, auto_unbox = TRUE, null = "null"), meta_path(path), useBytes = TRUE)
}

# Whether the server holds a newer version of a cached file, asking it at most
# once every `refresh_after` seconds and keeping the cached copy if it cannot be reached.
is_stale <- function(url, path, refresh_after) {
  meta <- tryCatch(jsonlite::fromJSON(meta_path(path)), error = function(e) list())
  if (as.numeric(Sys.time()) - as.numeric(meta$checked_at %||% 0) < refresh_after) {
    return(FALSE)
  }
  current <- http_head(url)
  if (is.null(current)) {
    return(FALSE)
  }
  stale <- if (!is.null(meta$last_modified) || !is.null(meta$content_length)) {
    !identical(current$last_modified, meta$last_modified) || !identical(current$content_length, meta$content_length)
  } else {
    !is.null(current$content_length) && as.numeric(current$content_length) != file.size(path)
  }
  if (!stale) write_meta(path, current)
  stale
}

#' Download a file to the cache and return its path.
#'
#' Published study files never change and are downloaded once. Files updated
#' in place (merged microdata) pass `refresh_after`, in seconds, and are
#' downloaded again when the server reports a new version.
download_file <- function(url, refresh_after = NULL, hosts = DOCUMENTS_HOST) {
  host <- url_host(url)
  if (!startsWith(url, "https://") || !host %in% hosts) {
    stop("Refusing to download from an unexpected host: ", host, call. = FALSE)
  }
  path <- cache_path(url)
  if (file.exists(path) && file.size(path) > 0 &&
    (is.null(refresh_after) || !is_stale(url, path, refresh_after))) {
    return(path)
  }
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  tmp <- tempfile(pattern = ".part-", tmpdir = dirname(path))
  on.exit(unlink(tmp), add = TRUE)
  version <- http_download(url, tmp)
  if (!file.rename(tmp, path)) stop("Could not publish downloaded file: ", path, call. = FALSE)
  write_meta(path, version)
  path
}
