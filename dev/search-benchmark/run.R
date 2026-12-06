# Study-search benchmark on the real register.
#
# For each case in queries.csv, finds the rank of the first expected study
# (a) searching the query alone and (b) adding its alternative queries, as an
# assistant would with alternative_queries, each without and with the question
# labels of the published catalogue. "target" cases are those the query alone
# misses or ranks low; "control" cases already work and must not get worse.
# The alternatives are what an assistant could plausibly send without knowing
# the register; they test the fusion, not the assistant.
#
# Run from the package root (needs the network, or fresh register and
# question caches):
#   Rscript dev/search-benchmark/run.R

suppressMessages(pkgload::load_all(quiet = TRUE))

DEPTH <- 100
cases <- utils::read.csv("dev/search-benchmark/queries.csv", stringsAsFactors = FALSE, encoding = "UTF-8")
split_list <- function(x) if (is.na(x) || !nzchar(x)) character() else strsplit(x, "|", fixed = TRUE)[[1]]

first_rank <- function(res, expected) {
  reos <- vapply(res$studies, `[[`, character(1), "reo")
  hit <- which(reos %in% expected)
  if (length(hit)) hit[1] else NA_integer_
}

# Question labels on or off: off turns the published catalogue off (and
# ignores any local one by pointing the cache of questions at nothing).
set_labels <- function(on) {
  if (on) Sys.unsetenv("CEO_MCP_QUESTIONS_URL") else Sys.setenv(CEO_MCP_QUESTIONS_URL = "none")
  .register$questions <- NULL
  .register$questions_failed <- NULL
}
real_catalogue_dir <- question_catalogue_dir
labels_on <- FALSE
assignInNamespace("question_catalogue_dir", function() {
  if (labels_on) real_catalogue_dir() else file.path(tempdir(), "no-questions")
}, "ceomcp")

run_cases <- function(on) {
  labels_on <<- on
  set_labels(on)
  # Warm up: download and index the catalogue once.
  invisible(local_search("warm up"))
  timing <- numeric()
  rows <- lapply(seq_len(nrow(cases)), function(i) {
    case <- cases[i, ]
    expected <- split_list(case$expected)
    alternatives <- split_list(case$alternatives)
    t0 <- Sys.time()
    alone <- local_search(case$query, limit = DEPTH)
    fused <- local_search(case$query, limit = DEPTH, alternative_queries = alternatives)
    timing[i] <<- as.numeric(Sys.time() - t0, units = "secs") / 2
    data.frame(rank_alone = first_rank(alone, expected), rank_fused = first_rank(fused, expected))
  })
  list(ranks = do.call(rbind, rows), seconds = mean(timing))
}

off <- run_cases(FALSE)
on <- run_cases(TRUE)
labelled <- length(unique(stats::na.omit(study_questions(register_index())$study)))

fmt <- function(r) ifelse(is.na(r), sprintf(">%d", DEPTH), as.character(r))
cat(sprintf(
  "Register: %d studies, %d with question labels. Rank of the first expected study (top %d).\n\n",
  length(register_index()$studies), labelled, DEPTH
))
cat("| Case | Kind | Query | Alternatives | Alone | Alone + labels | Alternatives | Alternatives + labels |\n")
cat("|---|---|---|---|---|---|---|---|\n")
for (i in seq_len(nrow(cases))) {
  cat(sprintf(
    "| %s | %s | %s | %d | %s | %s | %s | %s |\n", cases$id[i], cases$kind[i], cases$query[i],
    length(split_list(cases$alternatives[i])), fmt(off$ranks$rank_alone[i]), fmt(on$ranks$rank_alone[i]),
    fmt(off$ranks$rank_fused[i]), fmt(on$ranks$rank_fused[i])
  ))
}

score_line <- function(ranks) {
  rr <- ifelse(is.na(ranks), 0, 1 / ranks)
  sprintf(
    "top 1: %d/%d · top 10: %d/%d · MRR: %.2f", sum(ranks %in% 1), length(ranks),
    sum(!is.na(ranks) & ranks <= 10), length(ranks), mean(rr)
  )
}
cat("\n")
for (kind in unique(cases$kind)) {
  sel <- cases$kind == kind
  cat(sprintf("%-7s alone:                 %s\n", kind, score_line(off$ranks$rank_alone[sel])))
  cat(sprintf("%-7s alone + labels:        %s\n", kind, score_line(on$ranks$rank_alone[sel])))
  cat(sprintf("%-7s alternatives:          %s\n", kind, score_line(off$ranks$rank_fused[sel])))
  cat(sprintf("%-7s alternatives + labels: %s\n", kind, score_line(on$ranks$rank_fused[sel])))
}
cat(sprintf("\nMean time per search: %.2f s without labels, %.2f s with labels.\n", off$seconds, on$seconds))
