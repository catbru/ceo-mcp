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
  if (!length(supported)) return("no_spss")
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
  if (same_source && !refresh && identical(previous$metadata, metadata)) return("unchanged")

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
    tryCatch({
      study <- if (is.null(studies)) get_study(reos[[i]]) else studies[[i]]
      list(reo = reos[[i]], status = update_question_entry(study, refresh))
    }, error = function(e) list(reo = reos[[i]], status = "error", error = conditionMessage(e)))
  })
  status <- vapply(rows, `[[`, "", "status")
  list(
    updated = sum(status == "updated"), unchanged = sum(status == "unchanged"),
    no_spss = sum(status == "no_spss"), errors = sum(status == "error"), studies = rows
  )
}

search_questions <- function(query = NULL, alternative_queries = NULL, reos = NULL, limit = 20, offset = 0) {
  paths <- list.files(question_catalogue_dir(), pattern = "^[0-9]+\\.rds$", full.names = TRUE)
  if (!length(paths)) blocked("No local question catalogue. Run ceomcp::update_questions() before searching.")
  if (!is.null(reos)) {
    ids <- vapply(unlist(reos), normalise_reo, character(1))
    paths <- paths[basename(paths) %in% paste0(ids, ".rds")]
  }
  queries <- search_queries(query, alternative_queries)
  if (!length(queries) && is.null(reos)) blocked("Supply a query or REO numbers to browse indexed labels.")
  entries <- lapply(paths, read_question_entry)
  entries <- Filter(function(e) identical(e$version, QUESTION_CATALOGUE_VERSION), entries)
  rows <- unlist(lapply(entries, function(entry) {
    lapply(names(entry$labels), function(variable) {
      c(entry$metadata, list(variable = variable, label = unname(entry$labels[[variable]])))
    })
  }), recursive = FALSE)
  if (length(queries) && length(rows)) {
    index <- build_text_index(rows, c(label = 2, variable = 1))
    runs <- lapply(seq_along(queries), function(i) {
      score_query(index, queries[[i]], synonyms = i == 1L && length(stems(query)) > 0L)
    })
    # Count only full matches to at least one reformulation.
    matching <- Reduce(`|`, lapply(runs, `[[`, "all_terms"))
    if (any(matching)) {
      fused <- fuse_queries(runs, rep(TRUE, length(rows)))
      ranked <- order(-fused$score, seq_along(rows))
      hits <- ranked[matching[ranked]]
      rows <- lapply(hits, function(i) c(rows[[i]], list(found_by = queries[fused$found[i, ]])))
    } else {
      rows <- list()
    }
  }
  total <- length(rows)
  matched_reos <- unique(vapply(rows, `[[`, "", "reo"))
  offset <- max(0L, as.integer(offset))
  limit <- max(1L, min(100L, as.integer(limit)))
  page <- if (offset >= total) list() else rows[seq.int(offset + 1L, min(total, offset + limit))]
  out <- list(
    source = "SPSS variable labels (not verbatim questionnaire wording)",
    indexed_studies_in_scope = length(entries), matched_studies = length(matched_reos),
    matched_labels = total, returned = length(page), offset = offset, results = page,
    coverage_note = "Counts cover matches in the local catalogue only; labels may include derived variables."
  )
  if (offset + length(page) < total) out$next_offset <- offset + length(page)
  out
}
