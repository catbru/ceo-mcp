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

read_export <- function(path) {
  con <- gzfile(path, encoding = "UTF-8")
  on.exit(close(con))
  jsonlite::fromJSON(paste(readLines(con, warn = FALSE), collapse = "\n"), simplifyVector = FALSE)
}

test_that("the catalogue is exported as compressed JSON with a checksum", {
  local_fake_network()
  ceomcp::update_questions("9999")
  out <- withr::local_tempdir()
  info <- ceomcp:::export_questions(file.path(out, "questions.json.gz"))
  expect_equal(info$studies, 1)
  expect_equal(info$labels, 2)
  doc <- read_export(info$path)
  expect_equal(doc$format, "ceo-mcp-questions/1")
  expect_match(doc$built_at, "^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$")
  expect_match(doc$source, "Centre d'Estudis d'Opinió")
  expect_equal(doc$n_studies, 1)
  expect_equal(doc$n_labels, 2)
  study <- doc$studies[[1]]
  expect_equal(study$reo, "9999")
  expect_equal(study$file_index, 1)
  expect_null(study$stamp)
  # Labels keep their accents and their variable names.
  expect_equal(study$labels$P29, "Vol que Catalunya esdevingui un Estat independent?")
  expect_equal(study$labels$ESQ_DRET, "Autoubicació ideològica (0 extrema esquerra, 10 extrema dreta)")
  # The checksum file follows the sha256sum format.
  sha <- readLines(paste0(info$path, ".sha256"))
  expect_equal(sha, paste0(digest::digest(file = info$path, algo = "sha256"), "  questions.json.gz"))
})

test_that("the export can be limited to some studies and needs a catalogue", {
  local_fake_network()
  out <- withr::local_tempdir()
  expect_error(ceomcp:::export_questions(file.path(out, "q.json.gz")), "update_questions")
  ceomcp::update_questions("9999")
  info <- ceomcp:::export_questions(file.path(out, "q.json.gz"), reos = "700")
  expect_equal(info$studies, 0)
  expect_length(read_export(info$path)$studies, 0)
})

# ---------------------------------------------------- published catalogue

PUBLISHED_URL <- "https://github.com/jordi-munoz/ceo-mcp/releases/download/questions-catalogue/questions.json.gz"

housing_study <- function(reo = "1200", labels = list(LLOGUER = "Paga un lloguer per l'habitatge?", EDAT = "Quina edat té?")) {
  list(
    reo = reo, title = "Enquesta sobre l'habitatge", collection = "Sociopolítics",
    file = paste0(DOCS, "REO", reo, "_microdades_anonimitzades.sav"), file_index = 1, labels = labels
  )
}

# Serve a published catalogue, with its checksum, from the fake network.
serve_published <- function(net, studies, format = "ceo-mcp-questions/1", env = parent.frame()) {
  withr::local_envvar(CEO_MCP_QUESTIONS_URL = PUBLISHED_URL, .local_envir = env)
  doc <- list(
    format = format, built_at = "2026-12-06T16:42:36Z", source = "test",
    n_studies = length(studies), n_labels = sum(lengths(lapply(studies, `[[`, "labels"))), studies = studies
  )
  path <- file.path(net$served, "questions.json.gz")
  con <- gzfile(path, "wb")
  writeLines(enc2utf8(as.character(jsonlite::toJSON(doc, auto_unbox = TRUE))), con, useBytes = TRUE)
  close(con)
  con <- file(paste0(path, ".sha256"), "wb")
  writeLines(paste0(digest::digest(file = path, algo = "sha256"), "  questions.json.gz"), con)
  close(con)
  invisible(path)
}

test_that("without a local catalogue the published one is downloaded and searched", {
  net <- local_fake_network()
  serve_published(net, list(housing_study()))
  res <- ceomcp:::search_questions("lloguer")
  expect_equal(res$results[[1]]$reo, "1200")
  expect_equal(res$results[[1]]$variable, "LLOGUER")
  expect_equal(res$catalogue$published$built_at, "2026-12-06T16:42:36Z")
  expect_equal(res$catalogue$published$studies, 1)
  expect_equal(res$catalogue$local_studies, 0)
  expect_equal(net$downloads, 2)
  # Later searches use the copy on disk and the index in memory.
  ceomcp:::search_questions("edat")
  expect_equal(net$downloads, 2)
})

test_that("a newer published catalogue replaces the old one after the refresh period", {
  net <- local_fake_network()
  serve_published(net, list(housing_study()))
  ceomcp:::search_questions("lloguer")
  serve_published(net, list(housing_study(), housing_study("1201", list(VIVENDA = "Té habitatge propi?"))))
  # Within the refresh period nothing is checked.
  expect_equal(ceomcp:::search_questions("lloguer")$catalogue$published$studies, 1)
  withr::local_envvar(CEO_MCP_QUESTIONS_REFRESH = "0")
  net$version <- "Mon, 14 Dec 2026 05:00:00 GMT"
  res <- ceomcp:::search_questions("habitatge")
  expect_equal(res$catalogue$published$studies, 2)
  expect_setequal(vapply(res$results, `[[`, "", "reo"), c("1200", "1201"))
})

test_that("local entries are added to the published catalogue and take precedence", {
  net <- local_fake_network()
  serve_published(net, list(housing_study(), housing_study("9999", list(OLD = "Etiqueta antiga"))))
  ceomcp::update_questions("9999")
  res <- ceomcp:::search_questions(reos = c("9999", "1200"))
  expect_equal(res$indexed_studies_in_scope, 2)
  expect_setequal(vapply(res$results, `[[`, "", "variable"), c("P29", "ESQ_DRET", "LLOGUER", "EDAT"))
  expect_equal(res$catalogue$published$studies, 1)
  expect_equal(res$catalogue$local_studies, 1)
})

test_that("a published catalogue that does not match its checksum is refused", {
  net <- local_fake_network()
  path <- serve_published(net, list(housing_study()))
  con <- file(paste0(path, ".sha256"), "wb")
  writeLines(paste0(strrep("0", 64), "  questions.json.gz"), con)
  close(con)
  res <- ceomcp:::tool_search_questions(query = "lloguer")
  expect_match(res@error, "checksum")
  expect_match(res@error, "update_questions")
  expect_false(file.exists(ceomcp:::cache_path(PUBLISHED_URL)))
})

test_that("an unknown format is refused and malformed studies are dropped", {
  net <- local_fake_network()
  serve_published(net, list(housing_study()), format = "other/9")
  expect_error(ceomcp:::search_questions("lloguer"), "format")
  # A corrected file is picked up as a new version, once the failure has expired.
  .register <- get(".register", envir = asNamespace("ceomcp"))
  .register$questions_failed <- NULL
  withr::local_envvar(CEO_MCP_QUESTIONS_REFRESH = "0")
  net$version <- "Mon, 14 Dec 2026 05:00:00 GMT"
  bad_reo <- housing_study("../1200")
  bad_labels <- housing_study("1202", list(A = list("not", "a string")))
  serve_published(net, list(housing_study(), bad_reo, bad_labels))
  res <- ceomcp:::search_questions(reos = c("1200", "1202"))
  expect_equal(res$catalogue$published$studies, 1)
  expect_equal(unique(vapply(res$results, `[[`, "", "reo")), "1200")
})

test_that("an unreachable catalogue falls back to the local one, and is not retried at once", {
  net <- local_fake_network()
  withr::local_envvar(CEO_MCP_QUESTIONS_URL = PUBLISHED_URL)
  res <- ceomcp:::tool_search_questions(query = "lloguer")
  expect_match(res@error, "Could not get the published question catalogue")
  ceomcp::update_questions("9999")
  attempts <- 0
  local_mocked_bindings(verified_download = function(url) {
    attempts <<- attempts + 1
    stop("offline", call. = FALSE)
  })
  # The failure above is remembered: no new attempt within the period.
  res <- ceomcp:::search_questions("independència")
  expect_equal(attempts, 0)
  expect_equal(res$results[[1]]$variable, "P29")
  expect_match(res$catalogue$published_error, "Could not get the published")
})

test_that("the Socrata token is sent only to the register", {
  withr::local_envvar(SOCRATA_APP_TOKEN = "secret")
  expect_equal(ceomcp:::http_request("https://analisi.transparenciacatalunya.cat/resource/x.json")$headers$`X-App-Token`, "secret")
  expect_null(ceomcp:::http_request(PUBLISHED_URL)$headers$`X-App-Token`)
  expect_null(ceomcp:::http_request(paste0(DOCS, "x.sav"))$headers$`X-App-Token`)
})
