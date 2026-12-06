# Results ready for tables and charts: a source line to print under them, and
# the fieldwork dates of each wave for a time axis.

# The register held in memory, with the panel waves of make_panel().
local_wave_register <- function(env = parent.frame()) {
  withr::local_envvar(CEO_MCP_CACHE_DIR = withr::local_tempdir(.local_envir = env), .local_envir = env)
  wave <- function(reo, title, start, end) {
    list(
      reo = reo, t_tol_estudi = title, colleccio_estudi = "Longitudinals",
      dia_inici_treball_de_camp = paste0(start, "T00:00:00.000"), dia_final_treball_de_camp = paste0(end, "T00:00:00.000")
    )
  }
  rows <- list(
    wave("1093", "Enquesta longitudinal. 1a onada", "2023-03-01", "2023-04-15"),
    wave("1118", "Enquesta longitudinal. 2a onada", "2024-03-01", "2024-04-10"),
    wave("1151", "Enquesta longitudinal. 3a onada", "2025-03-01", "2025-04-20")
  )
  .register <- get(".register", envir = asNamespace("ceomcp"))
  .register$index <- list(value = ceomcp:::build_index(rows), expires = Sys.time() + 3600)
  withr::defer(.register$index <- NULL, envir = env)
}

local_no_register <- function(env = parent.frame()) {
  withr::local_envvar(CEO_MCP_CACHE_DIR = withr::local_tempdir(.local_envir = env), .local_envir = env)
  .register <- get(".register", envir = asNamespace("ceomcp"))
  .register$index <- NULL
}

test_that("the source note names the study, weight, base and confidence level", {
  res <- svy_frequencies(survey_ds(), "P1")
  expect_match(res$source_note, "^Font: Centre d'Estudis d'Opinió \\(CEO\\), REO 9999 \\(Prova\\)[.]")
  expect_match(res$source_note, "ponderat amb PONDERA")
  expect_match(res$source_note, paste0("n = ", res$method$base_unweighted, ";"))
  expect_match(res$source_note, "intervals de confiança del 95%")
  expect_match(res$source_note, "No són xifres oficials del CEO[.]$")
})

test_that("the source note says when the figures are unweighted, and uses Catalan thousands", {
  expect_match(svy_frequencies(survey_ds(), "P1", weight = "none")$source_note, "sense ponderar")
  note <- ceomcp:::source_note(list(reo = "1", study = "S", weight = "PONDERA", base_unweighted = 2000, confidence_level = 0.9))
  expect_match(note, "n = 2[.]000;")
  expect_match(note, "del 90%")
  expect_no_match(ceomcp:::source_note(list(reo = "1", study = "S", weight = "PONDERA")), "n = |interval")
})

test_that("every analysis result carries a source note", {
  ds <- survey_ds()
  expect_match(svy_crosstab(ds, "P1", "SEXE")$source_note, "REO 9999")
  expect_match(svy_mean(ds, "A", by = "SEXE")$source_note, "REO 9999")
  expect_match(svy_compare(ds, "P1", "SEXE", codes = "1")$source_note, "REO 9999")
  panel <- svy_panel_change(panel_ds(), "CAT_0_10", 1093, 1151)
  expect_match(panel$source_note, "fitxer acumulat longitudinal \\(Panel de prova\\)")
  expect_match(panel$source_note, paste0("n = ", panel$sample$with_valid_answers_in_both, " persones a totes dues onades"))
})

test_that("a trend's source note gives the range of bases per wave", {
  local_no_register()
  res <- svy_trend(panel_ds(), "CAT_0_10", drop_dk_na = TRUE)
  n <- vapply(res$waves, `[[`, numeric(1), "n_unweighted")
  expect_match(res$source_note, "^Font: Centre d'Estudis d'Opinió \\(CEO\\), fitxer acumulat longitudinal")
  expect_match(res$source_note, sprintf("n = %d–%d per onada;", min(n), max(n)))
})

test_that("trend waves carry their fieldwork dates from the register copy", {
  local_wave_register()
  res <- svy_trend(panel_ds(), "CAT_0_10", drop_dk_na = TRUE)
  first <- res$waves[[1]]
  expect_equal(first$wave, 1093)
  expect_equal(first$fieldwork_start, "2023-03-01")
  expect_equal(first$fieldwork_end, "2023-04-15")
  expect_equal(first$study, "Enquesta longitudinal. 1a onada")
})

test_that("without a register copy, trends have no dates and need no network", {
  local_no_register()
  local_mocked_bindings(http_get_json = function(...) stop("no network in this test"), .package = "ceomcp")
  res <- svy_trend(panel_ds(), "CAT_0_10", drop_dk_na = TRUE)
  expect_null(res$waves[[1]]$fieldwork_start)
})

test_that("a filter on the wave variable picks the waves of a trend", {
  local_no_register()
  res <- svy_trend(panel_ds(), "CAT_0_10", filters = "REO=1093,1151", drop_dk_na = TRUE)
  expect_equal(vapply(res$waves, `[[`, numeric(1), "wave"), c(1093, 1151))
  expect_null(res$waves_without_data)
  res <- svy_trend(panel_ds(), "CAT_0_10", filters = "reo=1118; SEXE=1", drop_dk_na = TRUE)
  expect_equal(vapply(res$waves, `[[`, numeric(1), "wave"), 1118)
  expect_equal(res$method$filters[[1]]$variable, "SEXE")
})

test_that("comparisons between waves carry their fieldwork dates", {
  local_wave_register()
  res <- svy_compare(panel_ds(), "CAT_0_10", "REO", statistic = "mean")
  expect_equal(res$groups[[1]]$fieldwork_start, "2023-03-01")
  expect_equal(res$groups[[2]]$study, "Enquesta longitudinal. 2a onada")
})

test_that("the workflow tells the assistant how to chart results", {
  w <- ceomcp:::WORKFLOW
  expect_match(w, "source_note")
  expect_match(w, "recompute")
  expect_match(w, "fieldwork_start")
})
