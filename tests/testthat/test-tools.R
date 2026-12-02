# The tools as the MCP client calls them, through the fake network.

test_that("every tool is defined", {
  names <- vapply(ceo_tools(), function(t) t@name, character(1))
  expect_setequal(names, c(
    "ceo_search_studies", "ceo_get_study", "ceo_read_document", "ceo_list_merged_datasets",
    "ceo_list_variables", "ceo_describe_variables", "ceo_frequencies", "ceo_crosstab",
    "ceo_summarize", "ceo_trend", "ceo_loaded_datasets", "ceo_panel_change"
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

test_that("merged datasets are listed", {
  withr::local_envvar(CEO_MCP_CACHE_DIR = withr::local_tempdir())
  res <- ceomcp:::tool_list_merged_datasets()
  expect_equal(res$datasets[[1]]$id, "bop_presencial")
  expect_length(res$datasets, 8)
  expect_false(res$datasets[[1]]$downloaded)
  expect_null(res$datasets[[1]]$size_mb)
})
