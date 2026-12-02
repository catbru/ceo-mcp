# "Valor perdut per ..." codes (1111-9999), undeclared in the SPSS files, are
# recognised by their label and excluded; means refuse codes that are not
# answers on the scale.

codes <- function(x) as.numeric(unclass(x))
panel_ds <- function(...) as_ceo_dataset(make_panel(...), "longitudinal", "Panel de prova", merged = TRUE)

test_that("missing-value labels are classified by their text", {
  type <- ceomcp:::missing_code_type(names(LOST))
  expect_equal(type, c("nonresponse", "structural", "structural", "structural", "structural", "nonresponse", "structural", "nonresponse"))
  expect_equal(ceomcp:::missing_code_type("Valor perdut per una raó nova"), "structural")
  expect_equal(ceomcp:::missing_code_type("No aplicable"), "structural")
  # The same numbers are valid codes elsewhere.
  expect_true(is.na(ceomcp:::missing_code_type("Membre del poder executiu (nacional, autonòmic i local)")))
  expect_true(is.na(ceomcp:::missing_code_type(NA_character_)))
})

test_that("more don't-know labels are recognised", {
  dk <- c("No ho sabria dir", "No el coneix", "No la coneix", "Prefereixo no contestar", "No ho sé / no puc decidir", "NS/NC")
  expect_true(all(ceomcp:::is_dk_na_label(dk)))
  expect_false(any(ceomcp:::is_dk_na_label(c("No (refresc)", "No treballo", "Notable", "Nacional"))))
})

test_that("structural codes are always excluded and non-response codes on request", {
  data <- make_panel()
  ds <- panel_ds()
  v <- codes(data$CAT_0_10)
  res <- svy_frequencies(ds, "CAT_0_10", filters = "REO=1093")
  shown <- vapply(res$rows, `[[`, numeric(1), "code")
  expect_false(8888 %in% shown)
  expect_true(7777 %in% shown)
  reasons <- vapply(res$method$excluded, `[[`, character(1), "reason")
  expect_true(any(grepl("always excluded", reasons)))
  expect_equal(res$method$base_unweighted, sum(data$REO == 1093 & v != 8888))

  res <- svy_frequencies(ds, "CAT_0_10", filters = "REO=1093", drop_dk_na = TRUE)
  shown <- vapply(res$rows, `[[`, numeric(1), "code")
  expect_true(all(shown <= 10))
  expect_equal(res$method$base_unweighted, sum(data$REO == 1093 & v <= 10))
})

test_that("valid codes above 1000 are kept", {
  res <- svy_frequencies(panel_ds(), "MUNICIPI")
  expect_setequal(vapply(res$rows, `[[`, numeric(1), "code"), c(8001, 8019, 8101))
  expect_null(res$method$excluded)
})

test_that("means exclude missing-value codes and match the weighted mean of real answers", {
  data <- make_panel()
  res <- svy_mean(panel_ds(), "CAT_0_10")
  v <- codes(data$CAT_0_10)
  ok <- v <= 10
  expect_equal(res$overall$mean, round(weighted.mean(v[ok], data$PONDERA[ok]), 4))
  expect_true(res$overall$mean >= 0 && res$overall$mean <= 10)
})

test_that("means refuse codes that are not answers on the scale", {
  ds <- panel_ds()
  expect_error(svy_mean(ds, "CAT_0_10", drop_dk_na = FALSE), "^BLOCKED.*7777 \\(Valor perdut per omissió de resposta\\)")
  expect_error(svy_mean(ds, "CAT_0_10", drop_dk_na = FALSE), "exclude_codes=\"CAT_0_10=7777\"", fixed = TRUE)
  # Excluding the code by hand is accepted.
  expect_silent(svy_mean(ds, "CAT_0_10", drop_dk_na = FALSE, exclude_codes = "CAT_0_10=7777"))

  # An unlabelled value outside the labelled scale is refused too.
  data <- make_panel()
  data$CAT_0_10[1:3] <- 97
  ds <- as_ceo_dataset(data, "longitudinal", "Prova", merged = TRUE)
  expect_error(svy_mean(ds, "CAT_0_10"), "97")
  # A don't-know code inside the scale (as in REO 1143) is refused unless dropped.
  data <- data.frame(
    CONSP = haven::labelled_spss(rep(1:7, 20), labels = c("Completament falsa" = 1, "No ho sé / no puc decidir" = 4, "Completament certa" = 7)),
    PONDERA = 1
  )
  ds <- as_ceo_dataset(data, "1143", "Prova")
  expect_error(svy_mean(ds, "CONSP", drop_dk_na = FALSE), "4 \\(No ho sé")
  expect_equal(svy_mean(ds, "CONSP")$overall$n_unweighted, 120)
})

test_that("waves where a question was not asked have no data in trends", {
  res <- svy_trend(panel_ds(), "ACORD", drop_dk_na = TRUE)
  expect_equal(vapply(res$waves, `[[`, numeric(1), "wave"), c(1093, 1151))
  expect_equal(res$waves_without_data, 1118)
  expect_equal(vapply(res$categories, `[[`, numeric(1), "code"), c(1, 2))
})

test_that("variable descriptions show the type of missing-value codes", {
  info <- ceomcp:::describe_variable(panel_ds(), "CAT_0_10")
  types <- vapply(info$value_labels, function(l) l$missing_type %||% "", character(1))
  expect_equal(types, c("", "", "nonresponse", "structural"))
  expect_match(info$missing_codes_note, "always")
})
