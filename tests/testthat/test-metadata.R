# Weight and design detection, and vote intention.

test_that("ambiguous weight names count only with a weighting label", {
  data <- make_survey_data()
  data$PONDERA <- NULL
  data$PES <- structure(round(runif(nrow(data), 50, 100), 1), label = "Pes de la persona (kg)")
  expect_null(ceomcp:::detect_weight(survey_ds(data)))
  data$PES <- structure(round(runif(nrow(data), 0.5, 1.5), 3), label = "Coeficient de ponderació")
  expect_equal(ceomcp:::detect_weight(survey_ds(data)), "PES")
})

test_that("the method states how the weight was chosen and the alternatives", {
  data <- make_survey_data()
  data$PONDERA_ENLINIA <- structure(runif(nrow(data), 0.5, 1.5), label = "Coeficient de ponderació (només en línia)")
  res <- svy_frequencies(survey_ds(data), "P1")
  expect_equal(res$method$weight, "PONDERA")
  expect_match(res$method$weight_detection, "automatic, by name")
  expect_equal(res$method$weight_alternatives[[1]]$name, "PONDERA_ENLINIA")
  res <- svy_frequencies(survey_ds(data), "P1", weight = "PONDERA_ENLINIA")
  expect_equal(res$method$weight_detection, "requested")
})

test_that("routes as clusters are flagged", {
  data <- make_survey_data()
  data$ID_RUTA <- rep(1:20, length.out = nrow(data))
  data$SECCIO_TEORICA <- NULL
  res <- svy_frequencies(survey_ds(data), "P1")
  expect_match(res$method$design, "ID_RUTA")
  expect_match(res$method$design_note, "underestimated")
})

test_that("direct vote intention carries a notice, and recoded versions are linked", {
  ds <- survey_ds()
  res <- svy_frequencies(ds, "INT_PARLAMENT_VOT")
  expect_match(res$vote_intention$notice, "not the CEO's vote estimate")
  expect_null(svy_frequencies(ds, "P1")$vote_intention)
  info <- ceomcp:::describe_variable(ds, "INT_PARLAMENT_VOT")
  expect_equal(info$recoded_version, "INT_PARLAMENT_VOT_R")
  expect_match(info$vote_intention, "not the CEO")
  expect_equal(ceomcp:::describe_variable(ds, "INT_PARLAMENT_VOT_R")$raw_version, "INT_PARLAMENT_VOT")
  res <- svy_crosstab(ds, "INT_PARLAMENT_VOT", "SEXE")
  expect_equal(res$vote_intention$variables, "INT_PARLAMENT_VOT")
})
