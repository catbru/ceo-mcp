# Text of register documents (questionnaires, reports, technical sheets).

DOCUMENT_ALIASES <- c(
  questionari = "questionari_1", questionnaire = "questionari_1",
  informe = "informe_resultats_1", informe_resultats = "informe_resultats_1", report = "informe_resultats_1"
)

# Text per page, cached next to the downloaded file.
extract_pages <- function(path) {
  cache <- paste0(path, ".pages.json")
  if (file.exists(cache)) {
    return(as.character(jsonlite::fromJSON(cache)))
  }
  if (tolower(tools::file_ext(path)) != "pdf") {
    blocked("Text extraction is only supported for PDF documents, not .%s.", tools::file_ext(path))
  }
  pages <- tryCatch(pdftools::pdf_text(path), error = function(e) blocked("Could not read the PDF: %s", conditionMessage(e)))
  pages <- gsub("[ \t]+\n", "\n", enc2utf8(pages))
  writeLines(jsonlite::toJSON(pages), cache, useBytes = TRUE)
  pages
}

document_pages <- function(reo, document) {
  study <- get_study(reo)
  key <- tolower(trimws(document))
  if (key %in% names(DOCUMENT_ALIASES)) key <- DOCUMENT_ALIASES[[key]]
  url <- study$documents[[key]]
  if (is.null(url)) {
    blocked(
      "REO %s has no document '%s'. Available: %s.", study$reo, document,
      if (length(study$documents)) paste(names(study$documents), collapse = ", ") else "none"
    )
  }
  list(study = study, url = url, pages = extract_pages(download_file(url)))
}

read_pages <- function(pages, start_page = 1, max_chars = 12000) {
  if (start_page < 1 || start_page > max(1, length(pages))) {
    blocked("start_page must be between 1 and %d.", length(pages))
  }
  out <- character()
  used <- 0
  last <- start_page - 1
  for (i in seq(start_page, length(pages))) {
    text <- pages[[i]]
    if (used > 0 && used + nchar(text) > max_chars) break
    if (used == 0 && nchar(text) > max_chars) text <- paste0(substr(text, 1, max_chars), "\n[page truncated]")
    out <- c(out, sprintf("--- page %d ---\n%s", i, text))
    used <- used + nchar(text)
    last <- i
  }
  result <- list(pages_total = length(pages), pages_returned = c(start_page, last), text = paste(out, collapse = "\n"))
  if (last < length(pages)) result$next_start_page <- last + 1
  if (!nzchar(trimws(paste(pages, collapse = "")))) {
    result$warning <- "No extractable text: the PDF is probably a scanned image."
  }
  result
}

# Accent- and case-insensitive search returning snippets of the original text.
# normalise_text() maps one character to one character, so positions in the
# normalised text are positions in the original.
search_pages <- function(pages, query, context_chars = 400, max_hits = 15) {
  needle <- normalise_text(query)
  if (!nzchar(needle)) {
    return(list())
  }
  hits <- list()
  for (i in seq_along(pages)) {
    text <- pages[[i]]
    norm <- normalise_text_keep_length(text)
    positions <- gregexpr(needle, norm, fixed = TRUE)[[1]]
    for (pos in positions[positions > 0]) {
      if (length(hits) >= max_hits) break
      a <- max(1, pos - context_chars %/% 2)
      b <- min(nchar(text), pos + nchar(needle) - 1 + context_chars %/% 2)
      hits[[length(hits) + 1]] <- list(page = i, snippet = trimws(substr(text, a, b)))
    }
  }
  hits
}
