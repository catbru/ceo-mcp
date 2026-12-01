# Offline tests on synthetic surveys shaped like CEO SPSS files. Estimates are
# compared with direct weighted calculations.

make_data <- function() {
  set.seed(42)
  n <- 400
  opinion <- sample(c(1, 2, 98, 99), n, replace = TRUE, prob = c(0.45, 0.45, 0.07, 0.03))
  scale <- sample(c(0:10, 98, 99), n, replace = TRUE, prob = c(rep(0.085, 11), 0.04, 0.025))
  scale[1:5] <- 97
  data.frame(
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
    PONDERA = runif(n, 0.5, 1.5),
    # 40 census sections in 4 strata; opinion is correlated within sections.
    SECCIO_TEORICA = sprintf("08019%05d", rep(1:40, each = 10)),
    CLUSTER_24 = rep(1:4, each = 100) * 1
  )
}

make_survey <- function() as_ceo_dataset(make_data(), "9999", "Enquesta de prova")

# Three waves; the opinion question was not asked in the second, and the first
# has no design variables.
make_merged <- function() {
  set.seed(7)
  n <- 300
  reo <- rep(c(1001, 1002, 1003), each = n / 3)
  opinion <- sample(c(1, 2, 98), n, replace = TRUE, prob = c(0.45, 0.45, 0.1))
  opinion[reo == 1002] <- NA
  seccio <- sprintf("08019%05d", rep(1:30, each = 10))
  seccio[reo == 1001] <- ""
  data.frame(
    PONDERA = runif(n, 0.5, 1.5),
    REO = reo,
    ANY = rep(c(2024, 2025, 2026), each = n / 3),
    MES = rep(c(3, 7, 11), each = n / 3),
    P29 = haven::labelled_spss(opinion, labels = c("Sí" = 1, "No" = 2, "No ho sap" = 98)),
    SECCIO_TEORICA = seccio,
    CLUSTER_24 = ifelse(reo == 1001, NA, rep(1:2, length.out = n))
  )
}

codes <- function(x) as.numeric(unclass(x))

test_that("the cache path matches the Python server", {
  old <- Sys.getenv("CEO_MCP_CACHE_DIR")
  Sys.setenv(CEO_MCP_CACHE_DIR = "/tmp/ceo")
  on.exit(Sys.setenv(CEO_MCP_CACHE_DIR = old))
  path <- ceostats:::cache_path("https://documents.dadesobertes.gencat.cat/ceo/docs/REO1169_microdades_anonimitzades.sav")
  expect_equal(basename(path), "2a16e816d7_REO1169_microdades_anonimitzades.sav")
  expect_equal(basename(dirname(path)), "files")
})

test_that("REO numbers and merged ids are recognised", {
  expect_equal(ceostats:::normalise_reo("REO 01169"), "1169")
  expect_equal(ceostats:::normalise_reo(1169), "1169")
  expect_error(ceostats:::normalise_reo("abc"), "^BLOCKED")
  expect_equal(ceostats:::merged_id("BOP-Presencial"), "bop_presencial")
  expect_equal(ceostats:::merged_id("acumulat bop presencial"), "bop_presencial")
  expect_null(ceostats:::merged_id("1169"))
})

test_that("version metadata are read within the refresh interval without asking the server", {
  path <- tempfile(fileext = ".sav")
  writeBin(as.raw(1:10), path)
  ceostats:::write_meta(path, list(last_modified = "Wed, 10 Dec 2025 10:00:00 GMT", content_length = "10"))
  meta <- jsonlite::fromJSON(paste0(path, ".meta.json"))
  expect_equal(meta$content_length, "10")
  # The URL is never contacted: the check was just recorded.
  expect_false(ceostats:::is_stale("https://invalid.example/file.sav", path, 3600))
})

test_that("SPSS files are read lazily, with their metadata", {
  path <- tempfile(fileext = ".sav")
  haven::write_sav(make_data(), path)
  ds <- ceostats:::read_microdata(path, "sav", "9999", "Prova", "https://example/file.sav")
  expect_equal(ds$n_rows, 400)
  expect_equal(names(ds$loaded), "OPINIO")
  expect_equal(ceostats:::variable_label(ds, "ESCALA"), "Autoubicació ideològica")
  res <- svy_mean(ds, "ESCALA")
  expect_setequal(names(ds$loaded), c("OPINIO", "ESCALA", "PONDERA", "SECCIO_TEORICA", "CLUSTER_24"))
  reasons <- vapply(res$method$excluded, `[[`, character(1), "reason")
  expect_true("declared missing in SPSS file" %in% reasons)
})

test_that("the weight variable is detected", {
  expect_equal(ceostats:::detect_weight(make_survey()), "PONDERA")
})

test_that("frequencies match the weighted proportions", {
  data <- make_data()
  res <- svy_frequencies(make_survey(), "OPINIO")
  v <- codes(data$OPINIO)
  expected <- round(100 * tapply(data$PONDERA, v, sum) / sum(data$PONDERA), 2)
  expect_equal(vapply(res$rows, `[[`, numeric(1), "percent"), unname(as.numeric(expected)))
  expect_equal(res$method$weight, "PONDERA")
  expect_equal(res$method$base_unweighted, 400)
  first <- res$rows[[1]]
  expect_true(first$ci_low < first$percent && first$percent < first$ci_high)
  expect_gt(first$se, 0)
})

test_that("design variables are used automatically, and can be switched off", {
  ds <- make_survey()
  auto <- svy_frequencies(ds, "OPINIO")
  none <- svy_frequencies(ds, "OPINIO", cluster = "none", strata = "none")
  expect_match(auto$method$design, "clusters: SECCIO_TEORICA; strata: CLUSTER_24")
  expect_match(none$method$design, "weights only")
  expect_equal(auto$rows[[1]]$percent, none$rows[[1]]$percent)
  expect_false(isTRUE(all.equal(auto$rows[[1]]$se, none$rows[[1]]$se)))
  expect_error(svy_frequencies(ds, "OPINIO", cluster = "NOPE"), "^BLOCKED")
})

test_that("don't know and no answer are dropped on request", {
  data <- make_data()
  res <- svy_frequencies(make_survey(), "OPINIO", drop_dk_na = TRUE)
  expect_equal(vapply(res$rows, `[[`, numeric(1), "code"), c(1, 2))
  expect_equal(res$method$excluded[[1]]$n, sum(codes(data$OPINIO) %in% c(98, 99)))
  expect_equal(sum(vapply(res$rows, `[[`, numeric(1), "percent")), 100, tolerance = 0.02)
})

test_that("weights can be switched off", {
  res <- svy_frequencies(make_survey(), "OPINIO", weight = "none")
  expect_equal(res$method$weight, "none (unweighted)")
  expect_equal(res$method$base_weighted, 400)
})

test_that("filters and exclusions are applied and recorded", {
  data <- make_data()
  res <- svy_frequencies(make_survey(), "OPINIO", filters = "SEXE=2; EDAT_GR=1,2", exclude_codes = "OPINIO=99")
  keep <- codes(data$SEXE) == 2 & codes(data$EDAT_GR) %in% c(1, 2)
  expect_equal(res$method$rows_after_filters, sum(keep))
  expect_equal(res$method$base_unweighted, sum(keep & codes(data$OPINIO) != 99))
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
  data <- make_data()
  res <- svy_mean(make_survey(), "ESCALA", by = "SEXE")
  v <- codes(data$ESCALA)
  w <- data$PONDERA
  ok <- v <= 10
  expect_equal(res$overall$mean, round(weighted.mean(v[ok], w[ok]), 4))
  expect_equal(res$overall$n_unweighted, sum(ok))
  reasons <- vapply(res$method$excluded, `[[`, character(1), "reason")
  expect_setequal(reasons, c("declared missing in SPSS file", "don't know / no answer"))
  women <- ok & codes(data$SEXE) == 2
  expect_equal(res$groups[[2]]$mean, round(weighted.mean(v[women], w[women]), 4))
  expect_true(res$groups[[2]]$ci_low < res$groups[[2]]$mean)
  expect_false(is.null(res$equal_means_test$p_value))
})

test_that("trends give one estimate per wave, each with its own design", {
  data <- make_merged()
  ds <- as_ceo_dataset(data, "bop_presencial", "Prova", merged = TRUE)
  res <- svy_trend(ds, "P29", drop_dk_na = TRUE)
  expect_equal(vapply(res$waves, `[[`, numeric(1), "wave"), c(1001, 1003))
  expect_equal(res$waves_without_data, 1002)
  first <- res$waves[[1]]
  expect_equal(first$any, 2024)
  sub <- data[data$REO == 1001 & codes(data$P29) %in% 1:2, ]
  expected <- 100 * sum(sub$PONDERA[codes(sub$P29) == 1]) / sum(sub$PONDERA)
  expect_equal(first$percent[1], round(expected, 2))
  expect_equal(first$n_unweighted, nrow(sub))
  # The first wave has no design variables; the last one does.
  expect_match(first$design, "weights only")
  expect_match(res$waves[[2]]$design, "within each wave")
  expect_true(all(first$ci_low < first$percent & first$percent < first$ci_high))
})

test_that("pooled analyses of merged files fall back to weights when design variables are incomplete", {
  ds <- as_ceo_dataset(make_merged(), "bop_presencial", "Prova", merged = TRUE)
  res <- svy_frequencies(ds, "P29", drop_dk_na = TRUE)
  expect_match(res$method$design, "weights only.*missing for [0-9]+ analysed cases")
  expect_equal(res$method$dataset, "bop_presencial")
  res <- svy_frequencies(ds, "P29", drop_dk_na = TRUE, filters = "REO=1003")
  expect_match(res$method$design, "clusters: SECCIO_TEORICA; strata: CLUSTER_24; within each wave")
})

test_that("tool errors are returned as error results", {
  res <- ceostats:::run_tool(stop("BLOCKED: test"))
  expect_s3_class(res, "ellmer::ContentToolResult")
  expect_equal(res@error, "BLOCKED: test")
})
