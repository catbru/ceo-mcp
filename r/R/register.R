# Register lookup and file downloads.
#
# The Python server owns search, documents and metadata. This file only does
# what the R server needs to analyse a study on its own: find the microdata URL
# for a REO number and download the file into the same cache, using the same
# file names, so that a file downloaded by either server is reused by the other.

REGISTRY_RESOURCE_URL <- "https://analisi.transparenciacatalunya.cat/resource/m5mb-xt5e.json"
DOCUMENTS_HOST <- "documents.dadesobertes.gencat.cat"
MICRODATA_FIELDS <- paste0("microdades_", 1:5)

# Preferred order when a study offers several microdata files. CSV and Excel
# files carry no labels; the Python server handles CSV.
FORMAT_PREFERENCE <- c("sav", "zsav", "zip", "dta")

.register <- new.env(parent = emptyenv())

blocked <- function(fmt, ...) {
  msg <- paste0("BLOCKED: ", sprintf(fmt, ...))
  stop(structure(class = c("ceo_blocked", "error", "condition"), list(message = msg, call = NULL)))
}

cache_dir <- function() {
  dir <- Sys.getenv("CEO_MCP_CACHE_DIR")
  if (nzchar(dir)) {
    return(path.expand(dir))
  }
  base <- Sys.getenv("XDG_CACHE_HOME")
  if (!nzchar(base)) {
    # Python's Path.home() is USERPROFILE on Windows, where R's "~" is Documents.
    home <- if (.Platform$OS.type == "windows") Sys.getenv("USERPROFILE") else path.expand("~")
    base <- file.path(home, ".cache")
  }
  file.path(base, "ceo-mcp")
}

# Same naming as CEOClient._cache_path in the Python server.
cache_path <- function(url) {
  path <- sub("[?#].*$", "", sub("^https?://[^/]+", "", url))
  name <- basename(utils::URLdecode(path))
  if (!nzchar(name)) name <- "file"
  digest <- substr(digest::digest(url, algo = "sha1", serialize = FALSE), 1, 10)
  file.path(cache_dir(), "files", paste0(digest, "_", name))
}

# Merged ("acumulades") microdata, outside the register and updated in place.
# Same identifiers as MERGED_DATASETS in the Python server's config.py.
MERGED_FILES_BASE <- paste0("https://", DOCUMENTS_HOST, "/ceo/docs/microdades_anonimitzades_")
MERGED_DATASETS <- c(
  bop_presencial = "Baròmetre d'Opinió Política, enquestes presencials (acumulat)",
  bop_telefonica = "Baròmetre d'Opinió Política, enquestes telefòniques (acumulat)",
  context = "Enquestes de context (acumulat)",
  vdg_telefonica = "Valoració del Govern, enquestes telefòniques (acumulat)",
  vdg_presencial = "Valoració del Govern, enquestes presencials (acumulat)",
  vdg_autoadministrada = "Valoració del Govern, enquestes autoadministrades (acumulat)",
  debats = "Debats (acumulat)",
  longitudinal = "Enquesta longitudinal (acumulat)"
)

merged_id <- function(source) {
  key <- gsub("[- ]", "_", normalise_text(source))
  key <- sub("^(acumulat|acumulada|merged)_", "", key)
  if (key %in% names(MERGED_DATASETS)) key else NULL
}

normalise_reo <- function(reo) {
  s <- trimws(sub("^REO", "", toupper(trimws(as.character(reo)))))
  s <- sub("^0+", "", s)
  if (!nzchar(s)) s <- "0"
  if (!grepl("^[0-9]+$", s)) {
    blocked(
      "'%s' is not a valid REO number or merged dataset. Use ceo_search_studies or ceo_list_merged_datasets on the ceo server.",
      reo
    )
  }
  s
}

register_record <- function(reo) {
  cached <- .register[[reo]]
  if (!is.null(cached)) {
    return(cached)
  }
  where <- utils::URLencode(sprintf("reo = '%s'", reo), reserved = TRUE)
  url <- paste0(REGISTRY_RESOURCE_URL, "?%24where=", where, "&%24limit=1")
  rows <- tryCatch(
    jsonlite::fromJSON(url, simplifyVector = FALSE),
    error = function(e) stop("Could not reach the REO register: ", conditionMessage(e), call. = FALSE)
  )
  if (!length(rows)) {
    blocked("REO %s is not in the register. Use ceo_search_studies on the ceo server to find studies.", reo)
  }
  .register[[reo]] <- rows[[1]]
  rows[[1]]
}

file_format <- function(url) {
  tolower(tools::file_ext(sub("[?#].*$", "", url)))
}

microdata_files <- function(record) {
  urls <- lapply(MICRODATA_FIELDS, function(f) {
    v <- record[[f]]
    if (is.list(v)) v <- v$url
    if (is.null(v) || !nzchar(trimws(v))) NULL else trimws(v)
  })
  urls <- Filter(Negate(is.null), urls)
  lapply(urls, function(u) list(url = u, format = file_format(u)))
}

choose_file <- function(files, index = NULL) {
  if (!is.null(index)) {
    if (index < 1 || index > length(files)) {
      blocked("file_index must be between 1 and %d.", length(files))
    }
    return(files[[index]])
  }
  rank <- vapply(files, function(f) {
    i <- match(f$format, FORMAT_PREFERENCE)
    if (is.na(i)) 99L else i
  }, integer(1))
  files[[order(rank)[1]]]
}

# Version metadata next to each download, in the same format as the Python
# server, so that either server can tell whether the other's copy is current.
meta_path <- function(path) paste0(path, ".meta.json")

server_version <- function(url) {
  headers <- tryCatch(curlGetHeaders(url), error = function(e) NULL)
  if (is.null(headers) || attr(headers, "status") != 200) {
    return(NULL)
  }
  value <- function(name) {
    line <- grep(paste0("^", name, ":"), headers, ignore.case = TRUE, value = TRUE)
    if (length(line)) trimws(sub("^[^:]+:", "", utils::tail(line, 1))) else NULL
  }
  list(last_modified = value("last-modified"), content_length = value("content-length"))
}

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
  current <- server_version(url)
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

`%||%` <- function(a, b) if (is.null(a)) b else a

download_file <- function(url, refresh_after = NULL) {
  host <- sub("^https://([^/]+).*$", "\\1", url)
  if (!startsWith(url, "https://") || host != DOCUMENTS_HOST) {
    stop("Refusing to download from an unexpected host: ", host, call. = FALSE)
  }
  path <- cache_path(url)
  if (file.exists(path) && file.size(path) > 0 &&
    (is.null(refresh_after) || !is_stale(url, path, refresh_after))) {
    return(path)
  }
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  tmp <- paste0(path, ".part")
  old <- options(timeout = max(as.numeric(Sys.getenv("CEO_MCP_DOWNLOAD_TIMEOUT", "300")), getOption("timeout")))
  on.exit(options(old), add = TRUE)
  ok <- tryCatch(utils::download.file(url, tmp, mode = "wb", quiet = TRUE) == 0, error = function(e) FALSE)
  if (!ok) {
    unlink(tmp)
    stop("Download failed: ", url, call. = FALSE)
  }
  file.rename(tmp, path)
  write_meta(path, server_version(url) %||% list(last_modified = NULL, content_length = as.character(file.size(path))))
  path
}
