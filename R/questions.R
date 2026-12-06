# The initial catalogue indexes SPSS labels, not questionnaire transcriptions.
QUESTION_CATALOGUE_VERSION <- 1L

question_catalogue_dir <- function() file.path(cache_dir(), "questions")

question_catalogue_file <- function(reo) file.path(question_catalogue_dir(), paste0(reo, ".rds"))

read_question_entry <- function(path) {
  if (file.exists(path)) readRDS(path)
}

update_question_entry <- function(study, refresh) {
  files <- study$microdata
  supported <- which(vapply(files, function(f) f$format %in% c("sav", "zsav"), logical(1)))
  if (!length(supported)) {
    return("no_spss")
  }
  file <- choose_file(files[supported])
  file_index <- match(file$field, vapply(files, `[[`, "", "field"))
  target <- question_catalogue_file(normalise_reo(study$reo))
  previous <- read_question_entry(target)
  metadata <- list(
    reo = study$reo, title = study$title, collection = study$collection,
    fieldwork_start = study$fieldwork_start, file = file$url, file_index = file_index
  )
  same_source <- identical(previous$version, QUESTION_CATALOGUE_VERSION) &&
    identical(previous$metadata$file, file$url)
  if (same_source && !refresh && identical(previous$metadata, metadata)) {
    return("unchanged")
  }

  if (!same_source || refresh) {
    path <- download_file(file$url, refresh_after = if (refresh) 0)
    labels <- previous$labels
    stamp <- file.mtime(path)
    if (!same_source || !identical(previous$stamp, stamp)) {
      meta <- read_spss_header(path)$meta
      labels <- vapply(meta, function(x) attr(x, "label", exact = TRUE) %||% "", character(1))
      labels <- labels[!is.na(labels) & nzchar(trimws(labels))]
    }
    if (same_source && identical(previous$metadata, metadata) && identical(previous$stamp, stamp)) {
      return("unchanged")
    }
  } else {
    labels <- previous$labels
    stamp <- previous$stamp
  }

  dir.create(dirname(target), recursive = TRUE, showWarnings = FALSE)
  tmp <- tempfile(pattern = ".questions-", tmpdir = dirname(target))
  on.exit(unlink(tmp), add = TRUE)
  saveRDS(list(version = QUESTION_CATALOGUE_VERSION, metadata = metadata, stamp = stamp, labels = labels), tmp)
  if (!file.rename(tmp, target)) stop("Could not publish the question catalogue entry: ", target, call. = FALSE)
  "updated"
}

#' Build or update the local catalogue of question-like SPSS variable labels.
#'
#' With no REOs, scans the register for studies with direct SAV or ZSAV links.
#' Set refresh to revalidate cached SPSS files against the server.
update_questions <- function(reos = NULL, refresh = FALSE) {
  if (is.null(reos)) {
    index <- register_index()
    if (is.null(index)) blocked("Could not load the register to update the question catalogue.")
    studies <- index$studies
    reos <- vapply(studies, `[[`, "", "reo")
  } else {
    reos <- unique(vapply(unlist(reos), normalise_reo, character(1), USE.NAMES = FALSE))
    studies <- NULL
  }
  rows <- lapply(seq_along(reos), function(i) {
    tryCatch(
      {
        study <- if (is.null(studies)) get_study(reos[[i]]) else studies[[i]]
        list(reo = reos[[i]], status = update_question_entry(study, refresh))
      },
      error = function(e) list(reo = reos[[i]], status = "error", error = conditionMessage(e))
    )
  })
  status <- vapply(rows, `[[`, "", "status")
  list(
    updated = sum(status == "updated"), unchanged = sum(status == "unchanged"),
    no_spss = sum(status == "no_spss"), errors = sum(status == "error"), studies = rows
  )
}

# The catalogue as one shareable file: gzip-compressed JSON (never RDS, which
# can carry code), with a sha256sum-style checksum next to it. A GitHub
# workflow builds it weekly and publishes it as a release asset, so that
# servers can download a few megabytes instead of every SPSS file.
QUESTIONS_EXPORT_FORMAT <- "ceo-mcp-questions/1"
QUESTIONS_EXPORT_SOURCE <- paste(
  "Variable labels of the SPSS microdata files published by the Centre d'Estudis d'Opinió (Generalitat de",
  "Catalunya) in the Registre d'Estudis d'Opinió, https://analisi.transparenciacatalunya.cat/d/m5mb-xt5e.",
  "Built with the ceomcp package; labels are not verbatim questionnaire wording."
)

export_questions <- function(path, reos = NULL) {
  paths <- list.files(question_catalogue_dir(), pattern = "^[0-9]+[.]rds$", full.names = TRUE)
  if (!length(paths)) blocked("No local question catalogue. Run ceomcp::update_questions() before exporting.")
  if (!is.null(reos)) {
    ids <- vapply(unlist(reos), normalise_reo, character(1))
    paths <- paths[sub("[.]rds$", "", basename(paths)) %in% ids]
  }
  entries <- Filter(function(e) identical(e$version, QUESTION_CATALOGUE_VERSION), lapply(paths, read_question_entry))
  entries <- entries[order(as.numeric(vapply(entries, function(e) e$metadata$reo, character(1))))]
  studies <- lapply(entries, function(e) {
    labels <- as.list(e$labels)
    names(labels) <- names(e$labels)
    c(e$metadata, list(labels = labels))
  })
  n_labels <- sum(vapply(entries, function(e) length(e$labels), integer(1)))
  doc <- list(
    format = QUESTIONS_EXPORT_FORMAT,
    built_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
    source = QUESTIONS_EXPORT_SOURCE,
    n_studies = length(studies), n_labels = n_labels, studies = studies
  )
  json <- enc2utf8(as.character(jsonlite::toJSON(doc, auto_unbox = TRUE, null = "null", digits = NA)))
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  tmp <- tempfile(pattern = ".questions-export-", tmpdir = dirname(path))
  on.exit(unlink(tmp), add = TRUE)
  con <- gzfile(tmp, "wb")
  writeLines(json, con, useBytes = TRUE)
  close(con)
  if (!file.rename(tmp, path)) stop("Could not write the exported catalogue: ", path, call. = FALSE)
  # Binary mode keeps a bare newline on every platform, as sha256sum -c expects.
  con <- file(paste0(path, ".sha256"), "wb")
  writeLines(paste0(digest::digest(file = path, algo = "sha256"), "  ", basename(path)), con)
  close(con)
  invisible(list(path = path, studies = length(studies), labels = n_labels))
}

QUESTIONS_NO_RESULTS_NOTE <- paste(
  "No label matched. The catalogue indexes the SPSS variable labels of the individual studies that publish",
  "a .sav or .zsav file, not the questionnaires: a label can be worded differently from the question, or",
  "truncated (in batteries the label often keeps only the introduction). Try alternative_queries with",
  "other wordings; search studies with ceo_search_studies and their questionnaires with",
  "ceo_read_document(search=...); or search the merged files with ceo_list_variables(reos=[\"all_merged\"], search=...)."
)

# ------------------------------------------------- the published catalogue
#
# The questions-catalogue workflow publishes the catalogue every week, so that
# a server downloads about 1 MB instead of every SPSS file. The file is used
# only if it matches its published SHA-256 checksum, and is checked for a new
# version at most once per CEO_MCP_QUESTIONS_REFRESH seconds. A failure is
# remembered for an hour so that searches do not wait on the network each time.

verified_download <- function(url) {
  hosts <- url_host(url)
  sums <- download_file(paste0(url, ".sha256"), refresh_after = questions_refresh(), hosts = hosts)
  expected <- tolower(sub("[[:space:]].*$", "", readLines(sums, n = 1, warn = FALSE)))
  if (!grepl("^[0-9a-f]{64}$", expected)) stop("The checksum file of the question catalogue is malformed.", call. = FALSE)
  path <- cache_path(url)
  matches <- function() file.exists(path) && identical(digest::digest(file = path, algo = "sha256"), expected)
  if (!matches()) {
    unlink(c(path, meta_path(path)))
    download_file(url, hosts = hosts)
    if (!matches()) {
      unlink(c(path, meta_path(path)))
      stop("The downloaded question catalogue does not match its checksum.", call. = FALSE)
    }
  }
  path
}

# Path of the verified published catalogue; NULL when it is turned off; an
# error condition when it cannot be had.
published_questions_file <- function() {
  url <- questions_url()
  if (!nzchar(url) || identical(tolower(url), "none")) {
    return(NULL)
  }
  failed <- .register$questions_failed
  if (!is.null(failed) && identical(failed$url, url) && Sys.time() < failed$until) {
    return(failed$error)
  }
  result <- tryCatch(verified_download(url), error = function(e) e)
  if (inherits(result, "error")) {
    remember_questions_failure(url, result)
    return(.register$questions_failed$error)
  }
  result
}

remember_questions_failure <- function(url, error) {
  message <- sprintf("Could not get the published question catalogue (%s)", conditionMessage(error))
  .register$questions_failed <- list(url = url, until = Sys.time() + 3600, error = simpleError(message))
}

QUESTION_METADATA_FIELDS <- c("reo", "title", "collection", "fieldwork_start", "file", "file_index")

# Read the published catalogue into entries shaped like the local ones,
# dropping any study whose number or labels are malformed.
read_published_questions <- function(path) {
  doc <- jsonlite::parse_gzjson_raw(readBin(path, "raw", file.size(path)), simplifyVector = FALSE)
  if (!identical(doc$format, QUESTIONS_EXPORT_FORMAT)) {
    stop(sprintf("Unsupported question catalogue format: %s", doc$format %||% "none"), call. = FALSE)
  }
  scalar <- function(x) (is.character(x) || is.numeric(x)) && length(x) == 1
  valid <- function(s) {
    is.character(s$reo) && length(s$reo) == 1 && grepl("^[0-9]+$", s$reo) &&
      is.list(s$labels) && (!length(s$labels) || !is.null(names(s$labels))) &&
      all(vapply(s$labels, function(l) is.character(l) && length(l) == 1, logical(1)))
  }
  studies <- Filter(valid, doc$studies)
  entries <- lapply(studies, function(s) {
    metadata <- s[intersect(QUESTION_METADATA_FIELDS, names(s))]
    metadata <- metadata[vapply(metadata, scalar, logical(1))]
    list(version = QUESTION_CATALOGUE_VERSION, metadata = metadata, labels = vapply(s$labels, identity, character(1)))
  })
  list(entries = entries, ids = vapply(studies, `[[`, character(1), "reo"), built_at = doc$built_at)
}

# The catalogue as one search index over all its labels: the published file
# plus the local entries built with update_questions(), which take precedence
# for the same study. It is kept in memory until a file is added, removed or
# rewritten. Reading the entries and building the index takes seconds for the
# whole register; a search on the cached index takes a fraction of that.
question_index <- function() {
  paths <- list.files(question_catalogue_dir(), pattern = "^[0-9]+[.]rds$", full.names = TRUE)
  published <- published_questions_file()
  published_path <- if (is.character(published)) published
  published_error <- if (inherits(published, "error")) conditionMessage(published)
  if (!length(paths) && is.null(published_path)) {
    if (!is.null(published_error)) {
      blocked("%s. Build a catalogue locally with ceomcp::update_questions().", published_error)
    }
    blocked("No question catalogue: the published one is turned off (CEO_MCP_QUESTIONS_URL). Run ceomcp::update_questions() before searching.")
  }
  files <- c(paths, published_path)
  info <- file.info(files)
  key <- paste(files, info$size, as.numeric(info$mtime), collapse = "|")
  hit <- .register$questions
  if (!is.null(hit) && identical(hit$key, key)) {
    return(c(hit$value, list(published_error = published_error)))
  }
  entries <- lapply(paths, read_question_entry)
  current <- vapply(entries, function(e) identical(e$version, QUESTION_CATALOGUE_VERSION), logical(1))
  entries <- entries[current]
  entry_ids <- sub("[.]rds$", "", basename(paths[current]))
  local_studies <- length(entries)
  catalogue <- list(local_studies = local_studies)
  if (!is.null(published_path)) {
    pub <- tryCatch(read_published_questions(published_path), error = function(e) e)
    if (inherits(pub, "error")) {
      remember_questions_failure(questions_url(), pub)
      if (!local_studies) blocked("%s. Build a catalogue locally with ceomcp::update_questions().", conditionMessage(.register$questions_failed$error))
      published_error <- conditionMessage(.register$questions_failed$error)
    } else {
      extra <- !pub$ids %in% entry_ids
      entries <- c(entries, pub$entries[extra])
      entry_ids <- c(entry_ids, pub$ids[extra])
      catalogue$published <- list(url = questions_url(), built_at = pub$built_at, studies = sum(extra))
    }
  }
  rows <- unlist(lapply(entries, function(entry) {
    lapply(names(entry$labels), function(variable) {
      c(entry$metadata, list(variable = variable, label = unname(entry$labels[[variable]])))
    })
  }), recursive = FALSE) %||% list()
  row_ids <- rep(entry_ids, vapply(entries, function(e) length(e$labels), integer(1)))
  value <- list(
    entry_ids = entry_ids,
    row_ids = row_ids,
    rows = rows,
    index = if (length(rows)) build_text_index(rows, c(label = 2, variable = 1)),
    routine = routine_labels(vapply(rows, function(r) r$label %||% "", character(1)), row_ids),
    catalogue = catalogue
  )
  .register$questions <- list(key = key, value = value)
  c(value, list(published_error = published_error))
}

search_questions <- function(query = NULL, alternative_queries = NULL, reos = NULL, limit = 20, offset = 0) {
  catalogue <- question_index()
  keep <- rep(TRUE, length(catalogue$rows))
  in_scope <- length(catalogue$entry_ids)
  if (!is.null(reos)) {
    ids <- vapply(unlist(reos), normalise_reo, character(1))
    keep <- catalogue$row_ids %in% ids
    in_scope <- sum(catalogue$entry_ids %in% ids)
  }
  queries <- search_queries(query, alternative_queries)
  if (!length(queries) && is.null(reos)) blocked("Supply a query or REO numbers to browse indexed labels.")
  hits <- which(keep)
  found <- NULL
  if (length(queries)) {
    hits <- integer()
    if (any(keep)) {
      runs <- lapply(seq_along(queries), function(i) {
        score_query(catalogue$index, queries[[i]], synonyms = i == 1L && length(stems(query)) > 0L)
      })
      # Count only full matches to at least one reformulation.
      matching <- keep & Reduce(`|`, lapply(runs, `[[`, "all_terms"))
      if (any(matching)) {
        fused <- fuse_queries(runs, keep)
        ranked <- order(-fused$score, seq_along(keep))
        hits <- ranked[matching[ranked]]
        found <- fused$found
      }
    }
  }
  total <- length(hits)
  matched_reos <- unique(catalogue$row_ids[hits])
  offset <- max(0L, as.integer(offset))
  limit <- max(1L, min(100L, as.integer(limit)))
  page <- if (offset >= total) integer() else hits[seq.int(offset + 1L, min(total, offset + limit))]
  results <- lapply(page, function(i) {
    row <- catalogue$rows[[i]]
    if (!is.null(found)) row$found_by <- queries[found[i, ]]
    row
  })
  out <- list(
    source = "SPSS variable labels (not verbatim questionnaire wording)",
    indexed_studies_in_scope = in_scope, matched_studies = length(matched_reos),
    matched_labels = total, returned = length(results), offset = offset, results = results,
    coverage_note = "Counts cover matches in the question catalogue only; labels may include derived variables.",
    catalogue = c(catalogue$catalogue, list(published_error = catalogue$published_error))
  )
  if (offset + length(results) < total) out$next_offset <- offset + length(results)
  if (!total && length(queries)) out$note <- QUESTIONS_NO_RESULTS_NOTE
  out
}
