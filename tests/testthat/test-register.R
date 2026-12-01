test_that("register records are normalised", {
  rec <- Filter(function(r) r$reo == "700", records())[[1]]
  s <- ceomcp:::study_from_record(rec)
  expect_equal(s$reo, "700")
  expect_equal(s$fieldwork_start, "2011-09-22")
  expect_equal(names(s$documents)[1], "fitxa_tecnica")
  expect_match(s$documents$questionari_1, "REO0700_questionari.pdf$")
  expect_false(s$has_microdata)
  row <- ceomcp:::summary_row(s)
  expect_null(row$fieldwork)
})

test_that("search queries are built from the filters", {
  q <- ceomcp:::build_search_query(collection = "bop", year_from = 2020, year_to = 2021, has_microdata = TRUE, ceo_own_only = TRUE)
  expect_match(q$`$where`, "colleccio_estudi = 'Baròmetres'", fixed = TRUE)
  expect_match(q$`$where`, "dia_inici_treball_de_camp >= '2020-01-01T00:00:00'", fixed = TRUE)
  expect_match(q$`$where`, "dia_inici_treball_de_camp < '2022-01-01T00:00:00'", fixed = TRUE)
  expect_match(q$`$where`, "microdades_1 IS NOT NULL", fixed = TRUE)
  expect_match(q$`$where`, "colleccio_estudi in (", fixed = TRUE)
  expect_false(grepl("Resta", q$`$where`))
  q <- ceomcp:::build_search_query(query = "habitatge", collection = "resta", methodology = "quantitative", promoter = "salut")
  expect_equal(q$`$q`, "habitatge")
  expect_match(q$`$where`, "Resta d''estudis de la Generalitat", fixed = TRUE)
  expect_match(q$`$where`, "metodologia_enquesta = 'quantitativa'", fixed = TRUE)
  expect_match(q$`$where`, "upper(promotors_estudi) like '%SALUT%'", fixed = TRUE)
})

test_that("REO numbers and merged ids are recognised", {
  expect_equal(ceomcp:::normalise_reo("REO 01169"), "1169")
  expect_equal(ceomcp:::normalise_reo(1169), "1169")
  expect_error(ceomcp:::normalise_reo("abc"), "^BLOCKED")
  expect_equal(ceomcp:::merged_id("BOP-Presencial"), "bop_presencial")
  expect_equal(ceomcp:::merged_id("acumulat bop presencial"), "bop_presencial")
  expect_null(ceomcp:::merged_id("1169"))
})

test_that("studies are fetched, cached and validated", {
  net <- local_fake_network()
  expect_equal(ceomcp:::get_study("REO9999")$reo, "9999")
  n <- length(net$queries)
  ceomcp:::get_study("9999")
  expect_equal(length(net$queries), n)
  expect_error(ceomcp:::get_study("123456"), "not in the register")
  expect_error(ceomcp:::get_study("bop_presencial"), "ceo_list_merged_datasets")
})

test_that("the cache path matches earlier versions", {
  withr::local_envvar(CEO_MCP_CACHE_DIR = "/tmp/ceo")
  path <- ceomcp:::cache_path("https://documents.dadesobertes.gencat.cat/ceo/docs/REO1169_microdades_anonimitzades.sav")
  expect_equal(basename(path), "2a16e816d7_REO1169_microdades_anonimitzades.sav")
  expect_equal(basename(dirname(path)), "files")
})

test_that("downloads go only to the documents host", {
  expect_error(ceomcp:::download_file("https://example.com/file.sav"), "unexpected host")
})

test_that("merged files are downloaded again when the server has a new version", {
  net <- local_fake_network()
  file.copy(file.path(net$served, "REO9999_microdades_anonimitzades.sav"), file.path(net$served, "microdades_anonimitzades_bop_presencial.sav"))
  ds <- load_study("bop_presencial")
  expect_true(ds$merged)
  expect_equal(net$downloads, 1)
  # Within the refresh interval the server is not asked again.
  load_study("bop_presencial")
  expect_equal(net$downloads, 1)
  withr::local_envvar(CEO_MCP_MERGED_REFRESH = "0")
  load_study("bop_presencial")
  expect_equal(net$downloads, 1)
  net$version <- "Wed, 14 Oct 2026 09:22:50 GMT"
  ds <- load_study("bop_presencial")
  expect_equal(net$downloads, 2)
  expect_equal(ds$n_rows, 400)
})

test_that("version metadata are shared through a file next to the download", {
  path <- withr::local_tempfile(fileext = ".sav")
  writeBin(as.raw(1:10), path)
  ceomcp:::write_meta(path, list(last_modified = "Wed, 10 Dec 2025 10:00:00 GMT", content_length = "10"))
  expect_equal(jsonlite::fromJSON(paste0(path, ".meta.json"))$content_length, "10")
  # The check was just recorded, so the server is not asked.
  local_mocked_bindings(http_head = function(url) stop("should not be called"))
  expect_false(ceomcp:::is_stale("https://invalid.example/file.sav", path, 3600))
})
