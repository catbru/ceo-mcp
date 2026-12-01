# Offline tests on a synthetic survey shaped like a CEO SPSS file. Estimates
# are compared with direct weighted calculations.

make_survey <- function() {
  set.seed(42)
  n <- 400
  opinion <- sample(c(1, 2, 98, 99), n, replace = TRUE, prob = c(0.45, 0.45, 0.07, 0.03))
  scale <- sample(c(0:10, 98, 99), n, replace = TRUE, prob = c(rep(0.085, 11), 0.04, 0.025))
  scale[1:5] <- 97
  data <- data.frame(
    OPINIO = haven::labelled_spss(opinion,
      labels = c("Sí" = 1, "No" = 2, "No ho sap" = 98, "No contesta" = 99),
      label = "Vol que Catalunya esdevingui un Estat independent?"
    ),
    ESCALA = haven::labelled_spss(scale,
      labels = c("Extrema esquerra" = 0, "Extrema dreta" = 10, "No ho sap" = 98, "No contesta" = 99),
      na_values = 97, label = "Autoubicació ideològica"
    ),
    SEXE = haven::labelled_spss(sample(1:2, n, replace = TRUE) * 1, labels = c("Home" = 1, "Dona" = 2)),
    EDAT_GR = haven::labelled_spss(sample(1:3, n, replace = TRUE) * 1, labels = c("18-34" = 1, "35-64" = 2, "65+" = 3)),
    PONDERA = runif(n, 0.5, 1.5)
  )
  as_ceo_dataset(data, "9999", "Enquesta de prova")
}

codes <- function(x) as.numeric(unclass(x))

test_that("the cache path matches the Python server", {
  withr_env <- Sys.getenv("CEO_MCP_CACHE_DIR")
  Sys.setenv(CEO_MCP_CACHE_DIR = "/tmp/ceo")
  on.exit(Sys.setenv(CEO_MCP_CACHE_DIR = withr_env))
  path <- ceostats:::cache_path("https://documents.dadesobertes.gencat.cat/ceo/docs/REO1169_microdades_anonimitzades.sav")
  expect_equal(basename(path), "2a16e816d7_REO1169_microdades_anonimitzades.sav")
  expect_equal(basename(dirname(path)), "files")
})

test_that("REO numbers are normalised and invalid ones blocked", {
  expect_equal(ceostats:::normalise_reo("REO 01169"), "1169")
  expect_equal(ceostats:::normalise_reo(1169), "1169")
  expect_error(ceostats:::normalise_reo("abc"), "^BLOCKED")
})

test_that("the weight variable is detected", {
  expect_equal(ceostats:::detect_weight(make_survey()), "PONDERA")
})

test_that("frequencies match the weighted proportions", {
  ds <- make_survey()
  res <- svy_frequencies(ds, "OPINIO")
  v <- codes(ds$data$OPINIO)
  w <- ds$data$PONDERA
  expected <- round(100 * tapply(w, v, sum) / sum(w), 2)
  expect_equal(vapply(res$rows, `[[`, numeric(1), "percent"), unname(as.numeric(expected)))
  expect_equal(res$method$weight, "PONDERA")
  expect_equal(res$method$base_unweighted, 400)
  first <- res$rows[[1]]
  expect_true(first$ci_low < first$percent && first$percent < first$ci_high)
  expect_gt(first$se, 0)
})

test_that("don't know and no answer are dropped on request", {
  ds <- make_survey()
  res <- svy_frequencies(ds, "OPINIO", drop_dk_na = TRUE)
  v <- codes(ds$data$OPINIO)
  expect_equal(vapply(res$rows, `[[`, numeric(1), "code"), c(1, 2))
  expect_equal(res$method$excluded[[1]]$n, sum(v %in% c(98, 99)))
  expect_equal(sum(vapply(res$rows, `[[`, numeric(1), "percent")), 100, tolerance = 0.02)
})

test_that("weights can be switched off", {
  res <- svy_frequencies(make_survey(), "OPINIO", weight = "none")
  expect_equal(res$method$weight, "none (unweighted)")
  expect_equal(res$method$base_weighted, 400)
})

test_that("filters and exclusions are applied and recorded", {
  ds <- make_survey()
  res <- svy_frequencies(ds, "OPINIO", filters = "SEXE=2; EDAT_GR=1,2", exclude_codes = "OPINIO=99")
  keep <- codes(ds$data$SEXE) == 2 & codes(ds$data$EDAT_GR) %in% c(1, 2)
  expect_equal(res$method$rows_after_filters, sum(keep))
  expect_equal(res$method$base_unweighted, sum(keep & codes(ds$data$OPINIO) != 99))
  expect_equal(res$method$filters[[2]]$keep_codes, c(1, 2))
})

test_that("malformed filters are blocked", {
  expect_error(svy_frequencies(make_survey(), "OPINIO", filters = "SEXE=dona"), "^BLOCKED")
})

test_that("unknown variables are blocked with suggestions", {
  expect_error(svy_frequencies(make_survey(), "OPINO"), "Similar names: OPINIO")
  expect_equal(ceostats:::resolve_var(make_survey(), "opinio", "row"), "OPINIO")
})

test_that("column percentages sum to 100 and the Rao-Scott test is reported", {
  res <- svy_crosstab(make_survey(), "OPINIO", "SEXE", drop_dk_na = TRUE)
  for (j in seq_along(res$columns)) {
    total <- sum(vapply(res$rows, function(r) r$cells[[j]]$percent, numeric(1)))
    expect_equal(total, 100, tolerance = 0.02)
  }
  expect_true(res$association$p_value >= 0 && res$association$p_value <= 1)
  expect_equal(sum(vapply(res$columns, `[[`, numeric(1), "base_unweighted")), res$method$base_unweighted)
})

test_that("total percentages sum to 100", {
  res <- svy_crosstab(make_survey(), "OPINIO", "SEXE", percent = "total")
  cells <- unlist(lapply(res$rows, function(r) vapply(r$cells, `[[`, numeric(1), "percent")))
  expect_equal(sum(cells), 100, tolerance = 0.05)
})

test_that("means exclude declared missing and don't-know codes", {
  ds <- make_survey()
  res <- svy_mean(ds, "ESCALA", by = "SEXE")
  v <- codes(ds$data$ESCALA)
  w <- ds$data$PONDERA
  ok <- v <= 10
  expect_equal(res$overall$mean, round(weighted.mean(v[ok], w[ok]), 4))
  expect_equal(res$overall$n_unweighted, sum(ok))
  reasons <- vapply(res$method$excluded, `[[`, character(1), "reason")
  expect_setequal(reasons, c("declared missing in SPSS file", "don't know / no answer"))
  women <- ok & codes(ds$data$SEXE) == 2
  expect_equal(res$groups[[2]]$mean, round(weighted.mean(v[women], w[women]), 4))
  expect_true(res$groups[[2]]$ci_low < res$groups[[2]]$mean)
  expect_false(is.null(res$equal_means_test$p_value))
})

test_that("tool errors are returned as error results", {
  res <- ceostats:::run_tool(stop("BLOCKED: test"))
  expect_s3_class(res, "ellmer::ContentToolResult")
  expect_equal(res@error, "BLOCKED: test")
})
