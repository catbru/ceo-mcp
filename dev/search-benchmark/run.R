# Study-search benchmark on the real register.
#
# For each case in queries.csv, finds the rank of the first expected study
# (a) searching the query alone and (b) adding its alternative queries, as an
# assistant would with alternative_queries. "target" cases are those the
# query alone misses or ranks low; "control" cases already work and must not
# get worse. The alternatives are what an assistant could plausibly send
# without knowing the register; they test the fusion, not the assistant.
#
# Run from the package root (needs the network, or a fresh register cache):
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

rows <- lapply(seq_len(nrow(cases)), function(i) {
  case <- cases[i, ]
  expected <- split_list(case$expected)
  alternatives <- split_list(case$alternatives)
  alone <- local_search(case$query, limit = DEPTH)
  fused <- local_search(case$query, limit = DEPTH, alternative_queries = alternatives)
  data.frame(
    id = case$id, kind = case$kind, query = case$query, n_alternatives = length(alternatives),
    rank_alone = first_rank(alone, expected), rank_fused = first_rank(fused, expected)
  )
})
results <- do.call(rbind, rows)

fmt <- function(r) ifelse(is.na(r), sprintf(">%d", DEPTH), as.character(r))
cat(sprintf("Register: %d studies. Rank of the first expected study (top %d).\n\n", length(register_index()$studies), DEPTH))
cat("| Case | Kind | Query | Alternatives | Query alone | With alternatives |\n|---|---|---|---|---|---|\n")
for (i in seq_len(nrow(results))) {
  r <- results[i, ]
  cat(sprintf("| %s | %s | %s | %d | %s | %s |\n", r$id, r$kind, r$query, r$n_alternatives, fmt(r$rank_alone), fmt(r$rank_fused)))
}

summary_row <- function(ranks) {
  rr <- ifelse(is.na(ranks), 0, 1 / ranks)
  sprintf("top 1: %d/%d · top 10: %d/%d · MRR: %.2f", sum(ranks %in% 1), length(ranks), sum(!is.na(ranks) & ranks <= 10), length(ranks), mean(rr))
}
cat("\n")
for (kind in c("target", "control")) {
  sel <- results$kind == kind
  cat(sprintf("%-7s query alone:       %s\n", kind, summary_row(results$rank_alone[sel])))
  cat(sprintf("%-7s with alternatives: %s\n", kind, summary_row(results$rank_fused[sel])))
}
