# Study search over a local copy of the register.
#
# The Socrata API matches text literally: "independencia" does not find
# "independència", nor "climatic" "climàtica". The whole register is about
# 2 MB, so it is kept on disk (refreshed with the register TTL) and searched
# here, ignoring accents and case, matching word forms through a light
# Catalan/Spanish stemmer, and expanding a few synonyms in Catalan, Spanish
# and English. The search covers study titles, objectives, summaries,
# descriptors, collections and promoters and, when the question catalogue is
# available, the labels of the questions of studies with SPSS microdata.

SEARCH_FIELD_WEIGHTS <- c(title = 3, descriptors = 2, objectives = 1, summary = 1, collection = 1, promoter = 0.5)

STOPWORDS <- c(
  "de", "del", "dels", "la", "el", "els", "les", "l", "d", "i", "a", "en", "per", "amb", "que", "un", "una",
  "uns", "unes", "al", "als", "o", "y", "e", "los", "las", "lo", "por", "para", "con", "se", "es", "sobre",
  "the", "of", "and", "in", "on", "to", "for", "about", "s"
)

# Suffixes stripped from accent-free words, longest first. A stem keeps at least four letters.
STEM_SUFFIXES <- c(
  "acions", "icions", "aments", "encies", "ancies", "iques", "itats", "istes", "ismes", "ament", "encia", "ancia",
  "cions", "itat", "ista", "isme", "acio", "icio", "ives", "ques", "ions", "cio", "ius", "iva", "ica", "ics",
  "io", "ic", "es", "s", "a", "e", "o"
)
STEM_SUFFIXES <- STEM_SUFFIXES[order(-nchar(STEM_SUFFIXES))]

search_tokens <- function(text) {
  if (is.null(text) || !length(text) || is.na(text)) {
    return(character())
  }
  words <- strsplit(gsub("[^a-z0-9]+", " ", normalise_text_keep_length(paste(text, collapse = " ")), perl = TRUE), " ", fixed = TRUE)[[1]]
  words[nzchar(words) & !words %in% STOPWORDS]
}

stem_word <- function(word) {
  for (suffix in STEM_SUFFIXES) {
    if (endsWith(word, suffix) && nchar(word) - nchar(suffix) >= 4) {
      return(substr(word, 1, nchar(word) - nchar(suffix)))
    }
  }
  word
}

stems <- function(text) vapply(search_tokens(text), stem_word, character(1), USE.NAMES = FALSE)

#' Which stems of `vocab` match the query stem `s`.
#'
#' Short stems must match exactly. Longer ones match when they share a prefix
#' of at least five letters covering 80% of the shorter stem, so that
#' "conspir" (conspiració) matches "conspirat" (conspiratives) and "independ"
#' matches "independent", but "habitatg" does not match "habitant".
stem_matches <- function(s, vocab) {
  if (nchar(s) < 5) {
    return(vocab == s)
  }
  common <- integer(length(vocab))
  for (j in seq_len(nchar(s))) {
    same <- common == j - 1L & substr(vocab, j, j) == substr(s, j, j)
    common[same] <- j
  }
  shorter <- pmin(nchar(vocab), nchar(s))
  # "Catalunya", in most titles and questions, matches only its own family:
  # "catal" (català) would otherwise match it as a prefix.
  same_family <- startsWith(vocab, "catalun") == startsWith(s, "catalun")
  vocab == s | (common >= 5 & common >= ceiling(0.8 * shorter) & same_family)
}

#' The register as an in-memory index, from the disk copy or the API.
#'
#' Returns NULL when neither is available, so that callers can fall back to
#' querying the API. With `network = FALSE`, only the copy in memory or on
#' disk is used, however old: for details such as wave dates, which are not
#' worth a download.
register_index <- function(network = TRUE) {
  hit <- .register$index
  if (!is.null(hit) && hit$expires > Sys.time()) {
    return(hit$value)
  }
  path <- file.path(cache_dir(), "register.json")
  fresh <- file.exists(path) && as.numeric(Sys.time()) - as.numeric(file.mtime(path)) < registry_ttl()
  if (!network) {
    rows <- if (file.exists(path)) tryCatch(jsonlite::fromJSON(path, simplifyVector = FALSE), error = function(e) NULL)
    if (!length(rows)) {
      return(NULL)
    }
    index <- build_index(rows)
    if (fresh) .register$index <- list(value = index, expires = Sys.time() + registry_ttl())
    return(index)
  }
  rows <- if (fresh) tryCatch(jsonlite::fromJSON(path, simplifyVector = FALSE), error = function(e) NULL)
  if (!length(rows)) {
    rows <- tryCatch(http_get_json(REGISTRY_RESOURCE_URL, list(`$limit` = 50000, `$order` = "reo")), error = function(e) NULL)
    if (length(rows)) {
      dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
      tmp <- paste0(path, ".part")
      writeLines(jsonlite::toJSON(rows, auto_unbox = TRUE, null = "null", digits = NA), tmp, useBytes = TRUE)
      file.rename(tmp, path)
    } else if (file.exists(path)) {
      rows <- tryCatch(jsonlite::fromJSON(path, simplifyVector = FALSE), error = function(e) NULL)
    }
  }
  if (!length(rows)) {
    return(NULL)
  }
  index <- build_index(rows)
  .register$index <- list(value = index, expires = Sys.time() + registry_ttl())
  index
}

build_index <- function(rows) {
  studies <- lapply(rows, study_from_record)
  build_text_index(studies, SEARCH_FIELD_WEIGHTS)
}

build_text_index <- function(studies, field_weights) {
  tokens <- list()
  study <- list()
  field_id <- list()
  for (field in names(field_weights)) {
    texts <- vapply(studies, function(s) s[[field]] %||% "", character(1))
    words <- strsplit(gsub("[^a-z0-9]+", " ", normalise_text_keep_length(texts), perl = TRUE), " ", fixed = TRUE)
    field_tokens <- lapply(words, function(w) unique(w[nzchar(w) & !w %in% STOPWORDS]))
    tokens[[field]] <- unlist(field_tokens, use.names = FALSE)
    study[[field]] <- rep(seq_along(studies), lengths(field_tokens))
    field_id[[field]] <- rep(match(field, names(field_weights)), length(tokens[[field]]))
  }
  tokens <- unlist(tokens, use.names = FALSE)
  study <- unlist(study, use.names = FALSE)
  field_id <- unlist(field_id, use.names = FALSE)
  weight <- unname(field_weights[field_id])
  if (!length(tokens)) {
    return(list(studies = studies, postings = data.frame(), vocab = character(), built = Sys.time()))
  }
  # Each distinct word is stemmed once.
  words <- unique(tokens)
  stem <- vapply(words, stem_word, character(1), USE.NAMES = FALSE)[match(tokens, words)]
  # One weight per stem and study: the sum over the fields it appears in,
  # counting each field once.
  unique_pairs <- !duplicated(data.frame(stem, study, field_id))
  key <- paste(stem, study, sep = "\r")[unique_pairs]
  summed <- rowsum(weight[unique_pairs], key, reorder = FALSE)
  parts <- strsplit(rownames(summed), "\r", fixed = TRUE)
  postings <- data.frame(
    stem = vapply(parts, `[`, character(1), 1),
    study = as.integer(vapply(parts, `[`, character(1), 2)),
    weight = summed[, 1]
  )
  list(studies = studies, postings = postings, vocab = unique(postings$stem), built = Sys.time())
}

PREFIX_WEIGHT <- 0.7
SYNONYM_WEIGHT <- 0.4

# Score of each study for one stem: the weight of its best matching vocabulary
# stem, with matches by prefix counting less than the same stem.
stem_scores <- function(index, s) {
  matched <- index$vocab[stem_matches(s, index$vocab)]
  scores <- numeric(length(index$studies))
  if (!length(matched)) {
    return(scores)
  }
  hits <- index$postings[index$postings$stem %in% matched, ]
  factor <- ifelse(hits$stem == s, 1, PREFIX_WEIGHT)
  best <- tapply(hits$weight * factor, hits$study, max)
  scores[as.integer(names(best))] <- best
  scores
}

#' Split a query into concepts: synonym groups found in it, then single words.
#'
#' Each concept is a list of alternative phrases, each a vector of stems.
query_concepts <- function(query, synonyms = TRUE) {
  q <- stems(query)
  used <- rep(FALSE, length(q))
  concepts <- list()
  phrases <- if (synonyms) {
    unlist(lapply(seq_along(SEARCH_SYNONYMS), function(g) {
      lapply(SEARCH_SYNONYMS[[g]], function(p) list(group = g, text = p, stems = stems(p)))
    }), recursive = FALSE)
  }
  phrases <- phrases[order(-vapply(phrases, function(p) length(p$stems), integer(1)))]
  for (p in phrases) {
    k <- length(p$stems)
    if (!k || k > length(q)) next
    for (start in seq_len(length(q) - k + 1)) {
      pos <- start:(start + k - 1)
      if (any(used[pos])) next
      if (all(mapply(function(a, b) stem_matches(a, b), q[pos], p$stems))) {
        used[pos] <- TRUE
        # The words as typed come first; synonyms count for less.
        concepts[[length(concepts) + 1]] <- list(
          text = paste(search_tokens(query)[pos], collapse = " "),
          alternatives = setdiff(SEARCH_SYNONYMS[[p$group]], p$text),
          phrases = c(list(q[pos]), lapply(setdiff(SEARCH_SYNONYMS[[p$group]], p$text), stems))
        )
        break
      }
    }
  }
  for (i in which(!used)) {
    concepts[[length(concepts) + 1]] <- list(text = search_tokens(query)[i], alternatives = NULL, phrases = list(q[i]))
  }
  concepts
}

# Score of each study for one concept: its best phrase, where every stem of a
# phrase must match. A phrase scores the mean weight of its stems, so that
# long synonyms do not outrank the words searched for.
concept_scores <- function(index, concept) {
  best <- numeric(length(index$studies))
  for (k in seq_along(concept$phrases)) {
    parts <- lapply(concept$phrases[[k]], function(s) stem_scores(index, s))
    score <- Reduce(`+`, parts) / length(parts) * Reduce(`&`, lapply(parts, `>`, 0))
    best <- pmax(best, score * if (k == 1) 1 else SYNONYM_WEIGHT)
  }
  best
}

study_year <- function(s) {
  date <- s$fieldwork_start %||% s$date_registered
  if (is.null(date)) NA_integer_ else as.integer(substr(date, 1, 4))
}

# The register's filters, applied to the local copy.
filter_studies <- function(studies, collection = NULL, descriptor = NULL, year_from = NULL, year_to = NULL,
                           methodology = NULL, has_microdata = NULL, ceo_own_only = FALSE, promoter = NULL) {
  keep <- rep(TRUE, length(studies))
  field <- function(name) vapply(studies, function(s) s[[name]] %||% NA_character_, character(1))
  contains <- function(values, needle) !is.na(values) & grepl(normalise_text(needle), normalise_text(values), fixed = TRUE)
  if (!is.null(collection)) {
    matched <- match_collection(collection)
    values <- field("collection")
    keep <- keep & (if (!is.null(matched)) values %in% matched else contains(values, collection))
  }
  if (isTRUE(ceo_own_only)) keep <- keep & field("collection") %in% KNOWN_COLLECTIONS[!startsWith(KNOWN_COLLECTIONS, "Resta")]
  if (!is.null(descriptor)) keep <- keep & contains(field("descriptors"), descriptor)
  if (!is.null(promoter)) keep <- keep & contains(field("promoter"), promoter)
  if (!is.null(methodology)) {
    m <- normalise_text(methodology)
    m <- c(quantitative = "quantitativa", qualitative = "qualitativa", mixed = "mixta")[m] %|na|% m
    keep <- keep & normalise_text(field("methodology")) %in% m
  }
  if (!is.null(has_microdata)) keep <- keep & vapply(studies, `[[`, logical(1), "has_microdata") == has_microdata
  years <- vapply(studies, study_year, integer(1))
  if (!is.null(year_from)) keep <- keep & !is.na(years) & years >= as.integer(year_from)
  if (!is.null(year_to)) keep <- keep & !is.na(years) & years <= as.integer(year_to)
  keep
}

NO_RESULTS_NOTE <- paste(
  "No study matched. The search covers study titles, objectives, summaries and descriptors, not individual",
  "questions; it ignores accents and word endings and adds some Catalan, Spanish and English synonyms.",
  "No result here does not mean the topic was never asked: omnibus, barometer and panel studies contain",
  "questions on many topics. Try broader or alternative terms, remove filters (descriptors are empty for",
  "studies registered since 2025), or search the questions of the merged files with",
  "ceo_list_variables(reos=[\"all_merged\"], search=...)."
)

NO_RESULTS_NOTE_WITH_QUESTIONS <- paste(
  "No study matched. The search covers study titles, objectives, summaries and descriptors, and the",
  "question labels of the studies that publish SPSS microdata; it ignores accents and word endings and",
  "adds some Catalan, Spanish and English synonyms. Older studies without microdata are searched by their",
  "description only. Try broader or alternative terms, remove filters, or search the questions of the",
  "merged files with ceo_list_variables(reos=[\"all_merged\"], search=...)."
)

# Alternative queries: reformulations sent by the assistant (synonyms, broader
# or related terms, names of study series), which supply the semantic matching
# that a lexical search lacks. Each query is ranked on its own and the rankings
# are combined by reciprocal rank fusion, so that studies found by several
# formulations rise. A small constant keeps the top of each ranking decisive,
# and each query is weighted by its specificity (an IDF-like weight), so that
# "transició energètica" (one study) counts more than "medi ambient" (dozens).
# dev/search-benchmark measures the effect on the real register.
MAX_ALTERNATIVE_QUERIES <- 6
RRF_K <- 10

# The query and its alternatives, without empty ones or repeats (same stems).
search_queries <- function(query = NULL, alternatives = NULL) {
  queries <- as.character(c(query, unlist(alternatives)))
  queries <- queries[!is.na(queries)]
  key <- vapply(queries, function(q) paste(stems(q), collapse = " "), character(1), USE.NAMES = FALSE)
  queries <- queries[nzchar(key) & !duplicated(key)]
  utils::head(queries, 1 + MAX_ALTERNATIVE_QUERIES)
}

# Question labels. Studies with microdata are also searched through the
# labels of their SPSS variables (the catalogue of ceo_search_questions), which
# name the topics of omnibus and barometer studies that their descriptions
# leave out. Only labels that match every term of a query count: terms spread
# over different questions, or a common word in an unrelated question ("Ha
# sentit parlar de...") do not make a study about a topic. Matching labels
# add QUESTION_FIELD_WEIGHT per term, saturating at QUESTION_SATURATION
# labels so that a long questionnaire does not outweigh the study's own
# description, and make the study a full match.
#
# Omnibus questionnaires touch on almost everything, so broad alternative
# queries find them all through their labels; in the fusion of several
# queries, a study found by a query only through its labels counts
# LABEL_ONLY_FUSION_WEIGHT of a study whose description matches, and the
# specificity of a query is measured on the descriptions. The values are
# tuned with dev/search-benchmark.
QUESTION_FIELD_WEIGHT <- 1.5
QUESTION_SATURATION <- 5
LABEL_ONLY_FUSION_WEIGHT <- 0.25
MAX_MATCHED_QUESTIONS <- 3
MATCHED_LABEL_CHARS <- 160

# Labels asked in more than a quarter of the studies are routine: sex, age,
# province, the interview language, the interviewer's notes, or the religion
# question that starts "Amb independència que...". They say nothing about
# what a study is about, so the study search ignores them (ceo_search_questions
# does not). Topical questions repeated in a series, such as the independence
# question of the BOP, are in fewer than a fifth. Item numbers ("P25.",
# "121.") are ignored when comparing labels.
ROUTINE_LABEL_SHARE <- 0.25
ROUTINE_LABEL_MIN_STUDIES <- 20

routine_labels <- function(labels, ids, share = ROUTINE_LABEL_SHARE, min_studies = ROUTINE_LABEL_MIN_STUDIES) {
  if (!length(labels)) {
    return(logical())
  }
  key <- sub("^\\S*[0-9]\\S*\\s+", "", trim(labels), perl = TRUE)
  key <- gsub("[^a-z]+", " ", normalise_text(key), perl = TRUE)
  # Open answers of a question: "... Literals (variable anonimitzada)".
  key <- trim(gsub("\\b(literals?|variable anonimitzada)\\b", " ", key, perl = TRUE))
  studies <- tapply(ids, key, function(x) length(unique(x)))
  as.vector(studies[key] > max(min_studies, share * length(unique(ids))))
}

# The question catalogue, with each label linked to its study in the register
# index (NA for studies not in it, and for routine labels), or NULL if there
# is no catalogue.
study_questions <- function(index) {
  catalogue <- tryCatch(question_index(), error = function(e) NULL)
  if (is.null(catalogue$index)) {
    return(NULL)
  }
  reos <- sub("^0+", "", vapply(index$studies, `[[`, character(1), "reo"))
  study <- match(catalogue$row_ids, reos)
  study[catalogue$routine %||% FALSE] <- NA_integer_
  list(
    index = catalogue$index, rows = catalogue$rows, study = study,
    info = compact(list(
      studies = length(unique(stats::na.omit(study))),
      built_at = catalogue$catalogue$published$built_at
    ))
  )
}

# Score of every study for one query, and whether it matched all its terms.
# With `questions`, also whether its description matched (`described`, for
# the fusion) and the labels that matched every term, best first.
score_query <- function(index, query, synonyms = TRUE, questions = NULL) {
  concepts <- query_concepts(query, synonyms)
  scores <- lapply(concepts, function(c) concept_scores(index, c))
  score <- Reduce(`+`, scores)
  all_terms <- Reduce(`&`, lapply(scores, `>`, 0))
  run <- list(concepts = concepts)
  if (!is.null(questions) && length(concepts)) {
    run$described <- list(all = all_terms, any = score > 0)
    label_scores <- lapply(concepts, function(c) concept_scores(questions$index, c))
    hits <- which(!is.na(questions$study) & Reduce(`&`, lapply(label_scores, `>`, 0)))
    asked <- tabulate(questions$study[hits], nbins = length(index$studies))
    score <- score + length(concepts) * QUESTION_FIELD_WEIGHT * pmin(1, asked / QUESTION_SATURATION)
    all_terms <- all_terms | asked > 0
    run$questions <- hits[base::order(-Reduce(`+`, label_scores)[hits])]
  }
  c(run, list(score = score, all_terms = all_terms))
}

# The best matching labels of study `i` over one or more query runs.
matched_questions <- function(i, runs, questions) {
  hits <- unique(unlist(lapply(runs, function(r) r$questions[questions$study[r$questions] == i])))
  lapply(utils::head(hits, MAX_MATCHED_QUESTIONS), function(h) {
    label <- questions$rows[[h]]$label
    list(variable = questions$rows[[h]]$variable, label = short_label(label))
  })
}

# Long labels keep their start (the question) and their end, where batteries
# name the item ("... si es pot justificar ...: L'eutan\u00e0sia").
short_label <- function(label, max_chars = MATCHED_LABEL_CHARS) {
  n <- nchar(label)
  if (n <= max_chars) {
    return(label)
  }
  head <- ceiling(0.6 * (max_chars - 3))
  tail <- max_chars - 3 - head
  paste0(trim(substr(label, 1, head)), " \u2026 ", trim(substr(label, n - tail + 1, n)))
}

interpreted_as <- function(concepts) lapply(concepts, function(c) compact(list(term = c$text, also_matches = c$alternatives)))

# Fuse the rankings of several queries. Within a query, tied studies share a
# rank; each query adds (K + 1) / (K + rank), which is 1 for its best studies.
fuse_queries <- function(runs, keep) {
  full <- any(vapply(runs, function(r) any(keep & r$all_terms), logical(1)))
  found <- matrix(FALSE, length(keep), length(runs))
  score <- rep(0, length(keep))
  for (i in seq_along(runs)) {
    hit <- keep & (if (full) runs[[i]]$all_terms else runs[[i]]$score > 0)
    if (!any(hit)) next
    described <- runs[[i]]$described[[if (full) "all" else "any"]] %||% hit
    rank <- rank(-runs[[i]]$score[hit], ties.method = "min")
    specificity <- log1p(sum(keep) / max(1, sum(hit & described))) / log1p(sum(keep))
    weight <- ifelse(described[hit], 1, LABEL_ONLY_FUSION_WEIGHT)
    score[hit] <- score[hit] + weight * specificity * (RRF_K + 1) / (RRF_K + rank)
    found[hit, i] <- TRUE
  }
  list(score = score, found = found, full = full)
}

#' Search the local copy of the register. Returns NULL if it is unavailable.
local_search <- function(query = NULL, collection = NULL, descriptor = NULL, year_from = NULL, year_to = NULL,
                         methodology = NULL, has_microdata = NULL, ceo_own_only = FALSE, promoter = NULL,
                         order = NULL, limit = 20, offset = 0, alternative_queries = NULL) {
  index <- register_index()
  if (is.null(index)) {
    return(NULL)
  }
  studies <- index$studies
  keep <- filter_studies(studies, collection, descriptor, year_from, year_to, methodology, has_microdata, ceo_own_only, promoter)
  score <- rep(0, length(studies))
  search <- list(mode = "local copy of the register (accent- and word-form-insensitive, with synonyms)")
  queries <- search_queries(query, alternative_queries)
  has_query <- length(queries) > 0
  questions <- if (has_query) study_questions(index)
  if (!is.null(questions)) search$question_labels <- questions$info
  found <- NULL
  runs <- list()
  if (length(queries) == 1) {
    run <- score_query(index, queries, questions = questions)
    runs <- list(run)
    score <- run$score
    if (any(keep & run$all_terms)) {
      keep <- keep & run$all_terms
      search$matched <- "all terms"
    } else {
      keep <- keep & score > 0
      search$matched <- "some terms (no study matched all of them)"
    }
    search$interpreted_as <- interpreted_as(run$concepts)
  } else if (length(queries) > 1) {
    # The alternatives are the assistant's own expansion: searched without the
    # built-in synonyms, which would turn them all into the same ranking.
    has_own_query <- length(stems(query)) > 0
    runs <- lapply(seq_along(queries), function(i) {
      score_query(index, queries[[i]], synonyms = i == 1 && has_own_query, questions = questions)
    })
    fused <- fuse_queries(runs, keep)
    score <- fused$score
    found <- fused$found
    keep <- keep & score > 0
    search$mode <- paste(
      "local copy of the register (accent- and word-form-insensitive). The query (with synonyms) and each",
      "alternative (without them) are ranked separately and combined by reciprocal rank fusion, each weighted",
      "by how few studies it matches; found_by lists the queries that found each study"
    )
    search$matched <- if (fused$full) {
      "all terms of at least one query"
    } else {
      "some terms (no study matched all the terms of any query)"
    }
    search$queries <- lapply(seq_along(runs), function(i) {
      list(query = queries[[i]], matches = sum(found[, i]), interpreted_as = interpreted_as(runs[[i]]$concepts))
    })
  }
  order <- order %||% if (has_query) "relevance" else "newest"
  registered <- vapply(studies, function(s) s$date_registered %||% "", character(1))
  reo <- suppressWarnings(as.numeric(vapply(studies, `[[`, character(1), "reo")))
  idx <- which(keep)
  idx <- idx[switch(order,
    relevance = base::order(-score[idx], -rank(registered)[idx], -reo[idx]),
    oldest = base::order(registered[idx], reo[idx]),
    base::order(-rank(registered)[idx], reo[idx])
  )]
  total <- length(idx)
  page <- utils::head(if (offset > 0) idx[-seq_len(offset)] else idx, limit)
  rows <- lapply(page, function(i) {
    row <- summary_row(studies[[i]])
    if (has_query) row$score <- round(score[i], 2)
    if (!is.null(found)) row$found_by <- queries[found[i, ]]
    if (!is.null(questions)) {
      hits <- matched_questions(i, if (is.null(found)) runs else runs[found[i, ]], questions)
      if (length(hits)) row$matched_questions <- hits
    }
    row
  })
  out <- list(total_matches = total, returned = length(rows), offset = offset, order = order, studies = rows, search = search)
  if (offset + length(rows) < total) out$next_offset <- offset + length(rows)
  if (!total) out$note <- if (is.null(questions)) NO_RESULTS_NOTE else NO_RESULTS_NOTE_WITH_QUESTIONS
  out
}
