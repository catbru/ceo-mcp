# The tools as the MCP client calls them, through the fake network.

test_that("every tool is defined", {
  names <- vapply(ceo_tools(), function(t) t@name, character(1))
  expect_setequal(names, c(
    "ceo_search_studies", "ceo_search_questions", "ceo_get_study", "ceo_read_document", "ceo_list_merged_datasets",
    "ceo_list_variables", "ceo_describe_variables", "ceo_frequencies", "ceo_crosstab",
    "ceo_summarize", "ceo_trend", "ceo_loaded_datasets", "ceo_compare", "ceo_panel_change"
  ))
})

test_that("the workflow runs from search to analysis", {
  local_fake_network()
  res <- ceomcp:::tool_search_studies(has_microdata = TRUE, limit = 5)
  expect_equal(res$studies[[1]]$reo, "9999")
  # Only the synthetic study has microdata.
  expect_equal(res$total_matches, 1)
  expect_match(res$search$mode, "local copy")

  res <- ceomcp:::tool_get_study(c("REO9999", "50"))
  expect_equal(vapply(res$studies, `[[`, "", "reo"), c("9999", "50"))

  res <- ceomcp:::tool_read_document("9999", search = "P29")
  expect_equal(res$hits[[1]]$page, 2)

  res <- ceomcp:::tool_list_variables("9999", search = "ideologica")
  expect_equal(res$studies[[1]]$variables[[1]]$name, "ESQ_DRET")
  expect_equal(res$studies[[1]]$detected_weight, "PONDERA")

  res <- ceomcp:::tool_describe_variables("9999", c("ESQ_DRET", "PONDERRA"))
  expect_equal(res$variables[[1]]$declared_missing[[1]]$lo, 99)
  expect_true(any(vapply(res$variables[[1]]$value_labels, `[[`, logical(1), "dk_na")))
  expect_equal(res$similar_names$PONDERRA, "PONDERA")

  res <- ceomcp:::tool_crosstab("9999", "P29", "SEXE", drop_dk_na = TRUE)
  expect_equal(res$method$weight, "PONDERA")
  expect_null(res$method$filters)

  res <- ceomcp:::tool_summarize("9999", "ESQ_DRET")
  expect_true(res$overall$mean >= 0 && res$overall$mean <= 10)

  res <- ceomcp:::tool_loaded_datasets()
  expect_equal(res$datasets[[1]]$source, "9999")
})

test_that("errors are actionable tool results", {
  local_fake_network()
  res <- ceomcp:::tool_frequencies("9999", "NOPE")
  expect_s3_class(res, "ellmer::ContentToolResult")
  expect_match(res@error, "ceo_list_variables")
  res <- ceomcp:::tool_list_variables("50")
  expect_match(res@error, "ceo_read_document")
  res <- ceomcp:::tool_get_study(character())
  expect_match(res@error, "at least one")
})

test_that("merged datasets are listed from the open-data catalogue", {
  local_fake_network()
  res <- ceomcp:::tool_list_merged_datasets()
  expect_equal(res$datasets[[1]]$id, "bop_presencial")
  expect_equal(res$datasets[[1]]$n_waves, 3)
  expect_equal(res$datasets[[1]]$mode, "Presencial")
  expect_equal(res$datasets[[2]]$id, "longitudinal")
  # Series missing from the catalogue come from the built-in list.
  expect_length(res$datasets, 8)
  expect_false(res$datasets[[1]]$downloaded)
  expect_null(res$datasets[[1]]$size_mb)
  expect_match(res$harmonised, "same variable names")
})

test_that("merged datasets fall back to the built-in list when the catalogue is unreachable", {
  net <- local_fake_network()
  net$catalogue_down <- TRUE
  res <- ceomcp:::tool_list_merged_datasets()
  expect_length(res$datasets, 8)
  expect_equal(res$datasets[[1]]$id, "bop_presencial")
  expect_null(res$datasets[[1]]$n_waves)
})

test_that("a study lists the merged files that hold it", {
  local_fake_network()
  res <- ceomcp:::tool_get_study("9999")
  merged <- res$studies[[1]]$in_merged_datasets
  expect_equal(merged[[1]]$id, "bop_presencial")
  expect_equal(merged[[1]]$filter, "REO=9999")
  res <- ceomcp:::tool_get_study("700")
  expect_null(res$studies[[1]]$in_merged_datasets)
})

test_that("variables are searched across downloaded merged files only", {
  net <- local_fake_network()
  file.copy(file.path(net$served, "REO9999_microdades_anonimitzades.sav"), file.path(net$served, "microdades_anonimitzades_bop_presencial.sav"))
  load_study("bop_presencial")
  res <- ceomcp:::tool_list_variables(list("all_merged"), search = "ideologica")
  expect_equal(res$merged_datasets[[1]]$source, "bop_presencial")
  expect_equal(res$merged_datasets[[1]]$variables[[1]]$name, "ESQ_DRET")
  expect_true("longitudinal" %in% res$not_searched)
  expect_equal(net$downloads, 1)
})

test_that("new analysis tools run through the tool layer", {
  local_fake_network()
  res <- ceomcp:::tool_compare("9999", "P29", "SEXE", codes = "1")
  expect_length(res$groups, 2)
  expect_equal(res$differences[[1]]$reference, 1)
  res <- ceomcp:::tool_summarize("9999", "IDX", index_variables = list("ESQ_DRET", "P29"), drop_dk_na = TRUE)
  expect_equal(res$variable$name, "IDX")
  expect_length(res$method$index$items, 2)
  res <- ceomcp:::tool_panel_change("9999", "P29", "1", "2")
  expect_match(res@error, "not a panel")
  res <- ceomcp:::tool_read_document("9999", search = "P29")
  expect_match(res$tables_warning, "layout")
})

test_that("a wave missing from the catalogue is found in a merged file in memory", {
  local_fake_network()
  data <- make_panel()
  ds <- as_ceo_dataset(data, "longitudinal", "Panel", merged = TRUE)
  .datasets <- get(".datasets", envir = asNamespace("ceomcp"))
  .datasets$items <- list("longitudinal:" = ds)
  found <- ceomcp:::merged_containing("1151")
  expect_equal(found[[1]]$id, "longitudinal")
  expect_match(found[[1]]$note, "does not list")
  # Listed waves are reported once, without the note.
  found <- ceomcp:::merged_containing("1093")
  expect_length(found, 1)
  expect_null(found[[1]]$note)
})

test_that("trends and panel change run through the tool layer", {
  local_fake_network()
  panel <- as_ceo_dataset(make_panel(), "longitudinal", "Panel", merged = TRUE)
  local_mocked_bindings(load_study = function(reo, file_index = NULL) panel)
  res <- ceomcp:::tool_trend("longitudinal", "ACORD", drop_dk_na = TRUE)
  expect_equal(res$waves_without_data, 1118)
  res <- ceomcp:::tool_panel_change("longitudinal", "CAT_0_10", "1093", "1151")
  expect_false(is.null(res$mean_change$change))
  res <- ceomcp:::tool_compare("longitudinal", "CAT_0_10", "REO", statistic = "mean")
  expect_match(res$method$comparison, "panel")
})

test_that("vote intention in a merged file points to each wave's report", {
  data <- data.frame(
    REO = rep(c(1, 2), 30), PONDERA = 1,
    INT_PARLAMENT_VOT = haven::labelled_spss(rep(1:3, 20), labels = c("A" = 1, "B" = 2, "C" = 3))
  )
  res <- svy_trend(as_ceo_dataset(data, "bop_presencial", "BOP", merged = TRUE), "INT_PARLAMENT_VOT")
  expect_match(res$vote_intention$official_estimate$how, "results report")
})
