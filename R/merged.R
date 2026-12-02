# The catalogue of merged ("acumulades") files.
#
# The CEO publishes it as open data (gp4k-sxxn): one row per series with its
# waves (REO numbers), dates, mode of administration, universe, status and
# files. It is read from there and cached with the register TTL; the series
# known in MERGED_DATASETS are the fallback when it cannot be reached. The
# list of waves can be incomplete, so the REO variable inside each file
# remains the authority on which waves it holds.

MERGED_SERIES_DATASET_ID <- "gp4k-sxxn"
MERGED_SERIES_URL <- paste0("https://", REGISTRY_DOMAIN, "/resource/", MERGED_SERIES_DATASET_ID, ".json")

merged_from_record <- function(r) {
  waves <- clean(r$reo)
  list(
    id = gsub("[- ]", "_", tolower(trim(r$codi_serie))),
    title = clean(r$titol_serie),
    mode = clean(r$mode_admin),
    fieldwork_start = as_date(r$data_inici),
    fieldwork_end = as_date(r$data_fi),
    waves = if (is.null(waves)) character() else trim(strsplit(waves, ",", fixed = TRUE)[[1]]),
    status = clean(r$estat),
    universe = clean(r$univers),
    url = clean(r$microdades_1),
    source = MERGED_SERIES_DATASET_ID
  )
}

static_merged <- function(id) {
  list(
    id = id, title = MERGED_DATASETS[[id]][["title"]], coverage = MERGED_DATASETS[[id]][["coverage"]],
    waves = character(), url = merged_files(id)[[1]]$url, source = "built-in list"
  )
}

#' Merged series, from the open-data catalogue or the built-in list.
merged_catalogue <- function() {
  hit <- .register$merged
  if (!is.null(hit) && hit$expires > Sys.time()) {
    return(hit$value)
  }
  rows <- tryCatch(http_get_json(MERGED_SERIES_URL, list(`$limit` = 1000)), error = function(e) NULL)
  series <- if (length(rows)) lapply(rows, merged_from_record) else list()
  series <- Filter(function(s) nzchar(s$id), series)
  ids <- vapply(series, `[[`, character(1), "id")
  for (id in setdiff(names(MERGED_DATASETS), ids)) series[[length(series) + 1]] <- static_merged(id)
  names(series) <- vapply(series, `[[`, character(1), "id")
  .register$merged <- list(value = series, expires = Sys.time() + if (length(rows)) registry_ttl() else 300)
  series
}

#' Merged series that include a REO, as listed in the catalogue or found in a
#' merged file already in memory.
merged_containing <- function(reo) {
  reo <- as.character(reo)
  out <- list()
  for (s in merged_catalogue()) {
    if (reo %in% s$waves) out[[s$id]] <- list(id = s$id, title = s$title, filter = paste0("REO=", reo))
  }
  for (ds in .datasets$items) {
    if (!isTRUE(ds$merged) || ds$reo %in% names(out) || !"REO" %in% names(ds$loaded)) next
    if (reo %in% as.character(codes_of(ds$loaded$REO))) {
      out[[ds$reo]] <- list(
        id = ds$reo, title = ds$title, filter = paste0("REO=", reo),
        note = "Found in the file, although the open-data catalogue does not list this wave."
      )
    }
  }
  unname(out)
}

merged_is_downloaded <- function(id) file.exists(cache_path(merged_files(id)[[1]]$url))
