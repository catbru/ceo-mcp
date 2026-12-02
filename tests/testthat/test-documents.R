test_that("search snippets keep the original text", {
  pages <- c("Pregunta 36. I, més concretament, vol que Catalunya esdevingui un Estat independent?")
  hits <- ceomcp:::search_pages(pages, "estat independent", context_chars = 20)
  expect_length(hits, 1)
  expect_equal(hits[[1]]$snippet, "vingui un Estat independent?")
  expect_length(ceomcp:::search_pages(pages, "mes concretament"), 1)
})

test_that("pages are read in order with a character limit", {
  pages <- c(strrep("a", 600), strrep("b", 600), strrep("c", 600))
  res <- ceomcp:::read_pages(pages, 1, 1000)
  expect_equal(res$pages_returned, c(1, 1))
  expect_equal(res$next_start_page, 2)
  expect_error(ceomcp:::read_pages(pages, 9), "^BLOCKED")
})

test_that("documents are downloaded, extracted and searched", {
  local_fake_network()
  doc <- ceomcp:::document_pages("9999", "questionari")
  expect_length(doc$pages, 3)
  expect_match(doc$url, "REO9999_questionari.pdf$")
  hits <- ceomcp:::search_pages(doc$pages, "estat independent")
  expect_equal(hits[[1]]$page, 2)
  expect_error(ceomcp:::document_pages("9999", "informe_resultats_2"), "Available")
})

test_that("spreadsheets are read as pages of rows, sheet by sheet", {
  for (ext in c("xls", "xlsx")) {
    path <- withr::local_tempfile(fileext = paste0(".", ext))
    file.copy(readxl::readxl_example(paste0("datasets.", ext)), path)
    pages <- ceomcp:::extract_pages(path)
    first <- readxl::excel_sheets(path)[1]
    expected <- readxl::read_excel(path, sheet = first)
    expect_match(pages[1], paste0("[sheet: ", first, ", rows 1-"), fixed = TRUE)
    expect_match(pages[1], paste(names(expected)[1:2], collapse = " | "), fixed = TRUE)
    # Numbers are written without binary noise.
    expect_false(grepl("99999999", paste(pages, collapse = "")))
    sheets <- regmatches(pages, regexpr("sheet: [a-z]+", pages))
    expect_setequal(unique(sheets), paste("sheet:", readxl::excel_sheets(path)))
    # The extracted pages are cached next to the file.
    expect_true(file.exists(paste0(path, ".pages.json")))
    expect_equal(ceomcp:::extract_pages(path), pages)
  }
})

test_that("CSV tables are read as pages of rows", {
  path <- withr::local_tempfile(fileext = ".csv")
  rows <- c("Pregunta;Sí;No", sprintf("P%d;%d,5;%d,5", 1:70, 1:70, 70:1))
  writeLines(rows, path, useBytes = TRUE)
  pages <- ceomcp:::extract_pages(path)
  expect_length(pages, 2)
  expect_match(pages[1], "Pregunta | Sí | No", fixed = TRUE)
  expect_match(pages[2], "[CSV, rows 61-71]", fixed = TRUE)
  hits <- ceomcp:::search_pages(pages, "P65")
  expect_equal(hits[[1]]$page, 2)
})

test_that("other formats are refused", {
  path <- withr::local_tempfile(fileext = ".docx")
  writeLines("x", path)
  expect_error(ceomcp:::extract_pages(path), "PDF, .xls, .xlsx and .csv")
})
