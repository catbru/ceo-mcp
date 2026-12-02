# Text of register documents (questionnaires, reports, technical sheets).

DOCUMENT_ALIASES <- c(
  questionari = "questionari_1", questionnaire = "questionari_1",
  informe = "informe_resultats_1", informe_resultats = "informe_resultats_1", report = "informe_resultats_1"
)

TABLE_ROWS_PER_PAGE <- 60
TABLE_FORMATS <- c("xls", "xlsx", "csv")

PDF_TABLE_WARNING <- paste(
  "Text extracted from a PDF does not keep the layout of tables: in dense numeric tables values can be",
  "attached to the wrong row or column. Take figures from the microdata whenever the study has them, or from",
  "the .xls/.csv statistical tables if published."
)

# Text per page, cached next to the downloaded file. Spreadsheets and CSV
# files are turned into pages of rows, one sheet after another.
extract_pages <- function(path) {
  cache <- paste0(path, ".pages.json")
  if (file.exists(cache)) {
    return(as.character(jsonlite::fromJSON(cache)))
  }
  ext <- tolower(tools::file_ext(path))
  pages <- if (ext == "pdf") {
    pages <- tryCatch(pdftools::pdf_text(path), error = function(e) blocked("Could not read the PDF: %s", conditionMessage(e)))
    gsub("[ \t]+\n", "\n", enc2utf8(pages))
  } else if (ext %in% c("xls", "xlsx")) {
    spreadsheet_pages(path)
  } else if (ext == "csv") {
    table_pages(csv_rows(path), "CSV")
  } else {
    blocked("Text extraction is supported for PDF, .xls, .xlsx and .csv documents, not .%s.", ext)
  }
  writeLines(jsonlite::toJSON(pages), cache, useBytes = TRUE)
  pages
}

# Rows as text, cells separated by " | ", in pages of TABLE_ROWS_PER_PAGE rows.
table_pages <- function(rows, where) {
  rows <- rows[nzchar(trim(gsub("|", "", rows, fixed = TRUE)))]
  if (!length(rows)) {
    return(character())
  }
  starts <- seq(1, length(rows), by = TABLE_ROWS_PER_PAGE)
  vapply(starts, function(s) {
    e <- min(length(rows), s + TABLE_ROWS_PER_PAGE - 1)
    sprintf("[%s, rows %d-%d]\n%s", where, s, e, paste(rows[s:e], collapse = "\n"))
  }, character(1))
}

spreadsheet_pages <- function(path) {
  sheets <- tryCatch(readxl::excel_sheets(path), error = function(e) blocked("Could not read the spreadsheet: %s", conditionMessage(e)))
  unlist(lapply(sheets, function(sheet) {
    data <- readxl::read_excel(path, sheet = sheet, col_names = FALSE, col_types = "list", .name_repair = "minimal")
    if (!nrow(data) || !ncol(data)) {
      return(character())
    }
    cells <- vapply(data, function(column) vapply(column, cell_text, character(1)), character(nrow(data)))
    cells <- matrix(cells, nrow = nrow(data))
    rows <- apply(cells, 1, function(r) sub("( \\| )+$", "", paste(r, collapse = " | ")))
    table_pages(enc2utf8(rows), paste0("sheet: ", sheet))
  }), use.names = FALSE)
}

# A spreadsheet cell as text; numbers without binary noise (3.9, not 3.8999999999999999).
cell_text <- function(value) {
  if (is.null(value) || !length(value) || is.na(value)) {
    return("")
  }
  if (is.numeric(value)) {
    return(format(signif(value, 12), scientific = FALSE, trim = TRUE, drop0trailing = TRUE))
  }
  trim(as.character(value))
}

csv_rows <- function(path) {
  for (encoding in c("UTF-8-BOM", "latin1")) {
    lines <- tryCatch(
      suppressWarnings(utils::read.csv(path, header = FALSE, sep = csv_separator(path), fileEncoding = encoding,
        colClasses = "character", check.names = FALSE, na.strings = character(), fill = TRUE, quote = "\""
      )),
      error = function(e) NULL
    )
    if (!is.null(lines)) {
      return(enc2utf8(apply(as.matrix(lines), 1, function(r) paste(trim(r), collapse = " | "))))
    }
  }
  blocked("Could not read the CSV document.")
}

csv_separator <- function(path) {
  first <- readLines(path, n = 1, warn = FALSE, encoding = "UTF-8")
  if (lengths(regmatches(first, gregexpr(";", first))) > lengths(regmatches(first, gregexpr(",", first)))) ";" else ","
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
  list(study = study, url = url, format = file_format(url), pages = extract_pages(download_file(url)))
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
