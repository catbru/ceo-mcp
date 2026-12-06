# Question catalogue: SPSS labels of the individual studies, indexed locally
# by update_questions() and searched by search_questions().

catalogue_path <- function(reo) file.path(ceomcp:::question_catalogue_dir(), paste0(reo, ".rds"))

test_that("the catalogue indexes the labels of studies with SPSS files", {
  net <- local_fake_network()
  res <- ceomcp::update_questions()
  expect_equal(res$updated, 1)
  expect_equal(res$no_spss, 3)
  expect_equal(res$errors, 0)
  entry <- readRDS(catalogue_path("9999"))
  expect_equal(entry$metadata$reo, "9999")
  expect_match(entry$metadata$file, "REO9999_microdades_anonimitzades.sav$")
  # Variables without a label are left out.
  expect_setequal(names(entry$labels), c("P29", "ESQ_DRET"))
  expect_equal(entry$labels[["P29"]], "Vol que Catalunya esdevingui un Estat independent?")
})

test_that("a second update reuses the catalogue, and refresh follows a new file", {
  net <- local_fake_network()
  ceomcp::update_questions("9999")
  downloads <- net$downloads
  res <- ceomcp::update_questions("9999")
  expect_equal(res$unchanged, 1)
  expect_equal(net$downloads, downloads)
  # Refresh with the same file on the server changes nothing.
  expect_equal(ceomcp::update_questions("9999", refresh = TRUE)$unchanged, 1)
  # A newer file on the server is downloaded again and re-read.
  net$version <- "Thu, 11 Dec 2025 10:00:00 GMT"
  Sys.setFileTime(file.path(ceomcp:::cache_dir(), list.files(ceomcp:::cache_dir(), pattern = "[.]sav$", recursive = TRUE)), Sys.time() - 3600)
  expect_equal(ceomcp::update_questions("9999", refresh = TRUE)$updated, 1)
  expect_gt(net$downloads, downloads)
})

test_that("studies that cannot be indexed are reported, not fatal", {
  local_fake_network()
  res <- ceomcp::update_questions(c("9999", "123456"))
  expect_equal(res$updated, 1)
  expect_equal(res$errors, 1)
  failed <- Filter(function(s) s$status == "error", res$studies)[[1]]
  expect_equal(failed$reo, "123456")
  expect_match(failed$error, "not in the register")
})

test_that("labels are searched by words, with alternatives and pagination", {
  local_fake_network()
  ceomcp::update_questions("9999")
  res <- ceomcp:::search_questions("independència")
  expect_equal(res$matched_labels, 1)
  expect_equal(res$matched_studies, 1)
  hit <- res$results[[1]]
  expect_equal(hit$reo, "9999")
  expect_equal(hit$variable, "P29")
  expect_equal(hit$file_index, 1)
  expect_equal(hit$found_by, "independència")
  expect_match(res$source, "not verbatim")
  # An alternative finds what the query misses.
  res <- ceomcp:::search_questions("xyzzy", alternative_queries = "ideològica")
  expect_equal(vapply(res$results, `[[`, "", "variable"), "ESQ_DRET")
  # With REOs and no query, the labels are listed, page by page.
  res <- ceomcp:::search_questions(reos = "9999", limit = 1)
  expect_equal(res$matched_labels, 2)
  expect_equal(res$returned, 1)
  expect_equal(res$next_offset, 1)
  expect_equal(ceomcp:::search_questions(reos = "9999", limit = 1, offset = 1)$returned, 1)
  # REOs outside the catalogue leave nothing in scope.
  res <- ceomcp:::search_questions("independència", reos = "700")
  expect_equal(res$indexed_studies_in_scope, 0)
  expect_equal(res$matched_labels, 0)
})

test_that("no match explains what the catalogue covers and what to try", {
  local_fake_network()
  ceomcp::update_questions("9999")
  res <- ceomcp:::search_questions("xyzzy")
  expect_equal(res$matched_labels, 0)
  expect_match(res$note, "SPSS variable labels")
  expect_match(res$note, "alternative_queries")
  expect_match(res$note, "ceo_read_document")
  expect_match(res$note, "all_merged")
})

test_that("the tool asks for the catalogue or a query when they are missing", {
  local_fake_network()
  res <- ceomcp:::tool_search_questions(query = "independència")
  expect_s3_class(res, "ellmer::ContentToolResult")
  expect_match(res@error, "update_questions")
  ceomcp::update_questions("9999")
  res <- ceomcp:::tool_search_questions()
  expect_match(res@error, "query or REO numbers")
  res <- ceomcp:::tool_search_questions(query = "independència", alternative_queries = list("estat independent"))
  expect_equal(res$results[[1]]$variable, "P29")
})

test_that("the index is kept in memory until the catalogue changes", {
  local_fake_network()
  ceomcp::update_questions("9999")
  reads <- 0
  real <- ceomcp:::read_question_entry
  local_mocked_bindings(read_question_entry = function(path) {
    reads <<- reads + 1
    real(path)
  })
  ceomcp:::search_questions("independència")
  ceomcp:::search_questions("ideològica")
  expect_equal(reads, 1)
  # A changed entry rebuilds the index.
  Sys.setFileTime(catalogue_path("9999"), Sys.time() + 60)
  ceomcp:::search_questions("independència")
  expect_equal(reads, 2)
})
