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
