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

QUESTIONS_NO_RESULTS_NOTE <- paste(
  "No label matched. The catalogue indexes the SPSS variable labels of the individual studies that publish",
  "a .sav or .zsav file, not the questionnaires: a label can be worded differently from the question, or",
  "truncated (in batteries the label often keeps only the introduction). Try alternative_queries with",
  "other wordings; search studies with ceo_search_studies and their questionnaires with",
  "ceo_read_document(search=...); or search the merged files with ceo_list_variables(reos=[\"all_merged\"], search=...)."
)

# The catalogue as one search index over all its labels, kept in memory until
# a catalogue file is added, removed or rewritten. Reading the entries and
# building the index takes seconds for the whole register; a search on the
# cached index takes a fraction of that.
question_index <- function() {
  paths <- list.files(question_catalogue_dir(), pattern = "^[0-9]+[.]rds$", full.names = TRUE)
  if (!length(paths)) {
    return(NULL)
  }
  info <- file.info(paths)
  key <- paste(paths, info$size, as.numeric(info$mtime), collapse = "|")
  hit <- .register$questions
  if (!is.null(hit) && identical(hit$key, key)) {
    return(hit$value)
  }
  entries <- lapply(paths, read_question_entry)
  current <- vapply(entries, function(e) identical(e$version, QUESTION_CATALOGUE_VERSION), logical(1))
  entries <- entries[current]
  entry_ids <- sub("[.]rds$", "", basename(paths[current]))
  rows <- unlist(lapply(entries, function(entry) {
    lapply(names(entry$labels), function(variable) {
      c(entry$metadata, list(variable = variable, label = unname(entry$labels[[variable]])))
    })
  }), recursive = FALSE) %||% list()
  value <- list(
    entry_ids = entry_ids,
    row_ids = rep(entry_ids, vapply(entries, function(e) length(e$labels), integer(1))),
    rows = rows,
    index = if (length(rows)) build_text_index(rows, c(label = 2, variable = 1))
  )
  .register$questions <- list(key = key, value = value)
  value
}

search_questions <- function(query = NULL, alternative_queries = NULL, reos = NULL, limit = 20, offset = 0) {
  catalogue <- question_index()
  if (is.null(catalogue)) blocked("No local question catalogue. Run ceomcp::update_questions() before searching.")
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
    coverage_note = "Counts cover matches in the local catalogue only; labels may include derived variables."
  )
  if (offset + length(results) < total) out$next_offset <- offset + length(results)
  if (!total && length(queries)) out$note <- QUESTIONS_NO_RESULTS_NOTE
  out
}
