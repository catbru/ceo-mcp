# The panel: the same people in several waves of the longitudinal file.

codes <- function(x) as.numeric(unclass(x))
panel_ds <- function(...) as_ceo_dataset(make_panel(...), "longitudinal", "Panel de prova", merged = TRUE)

test_that("the panel identifier is detected only when people repeat across waves of a merged file", {
  expect_equal(ceomcp:::panel_id(panel_ds()), "ID_ANONIM")
  expect_null(ceomcp:::panel_id(as_ceo_dataset(make_panel(), "1093", "Una onada")))
  data <- make_panel()
  data$ID_ANONIM <- seq_len(nrow(data))
  expect_null(ceomcp:::panel_id(as_ceo_dataset(data, "longitudinal", "Prova", merged = TRUE)))
})

test_that("pooling panel waves clusters on the person", {
  ds <- panel_ds()
  pooled <- svy_mean(ds, "CAT_0_10")
  expect_match(pooled$method$design, "^clusters: ID_ANONIM \\(panel")
  expect_false(pooled$method$waves_independent)
  expect_equal(pooled$method$panel_id, "ID_ANONIM")
  # Treating repeated answers as independent understates the standard error.
  naive <- svy_mean(ds, "CAT_0_10", cluster = "none")
  expect_gt(pooled$overall$se, naive$overall$se)
  expect_equal(pooled$overall$mean, naive$overall$mean)
  one_wave <- svy_mean(ds, "CAT_0_10", filters = "REO=1093")
  expect_match(one_wave$method$design, "weights only")
})

test_that("trends on a panel warn against comparing overlapping intervals", {
  res <- svy_trend(panel_ds(), "CAT_0_10", drop_dk_na = TRUE)
  expect_match(res$method$panel_note, "ceo_panel_change")
})

test_that("paired change in a mean uses the people present in both waves", {
  data <- make_panel()
  res <- svy_panel_change(panel_ds(), "CAT_0_10", 1093, 1151)
  v <- codes(data$CAT_0_10)
  a <- data[data$REO == 1093, ]
  b <- data[data$REO == 1151, ]
  both <- merge(
    data.frame(ID_ANONIM = a$ID_ANONIM, y0 = codes(a$CAT_0_10)),
    data.frame(ID_ANONIM = b$ID_ANONIM, y1 = codes(b$CAT_0_10), w = b$PONDERA)
  )
  ok <- both$y0 <= 10 & both$y1 <= 10
  expect_equal(res$sample$in_both_waves, nrow(both))
  expect_equal(res$sample$with_valid_answers_in_both, sum(ok))
  expect_equal(res$mean_change$change, round(weighted.mean(both$y1[ok] - both$y0[ok], both$w[ok]), 4))
  expect_equal(res$mean_change$mean_from, round(weighted.mean(both$y0[ok], both$w[ok]), 4))
  expect_true(res$mean_change$ci_low < res$mean_change$change && res$mean_change$change < res$mean_change$ci_high)
  expect_true(res$mean_change$p_value >= 0 && res$mean_change$p_value <= 1)
  # No panel weight: the later wave's weight is used and said so.
  expect_equal(res$method$weight, "PONDERA")
  expect_match(res$method$weight_note, "no panel weight")
})

test_that("a panel weight is preferred when the file has one", {
  ds <- as_ceo_dataset(make_panel(panel_weight = TRUE), "longitudinal", "Prova", merged = TRUE)
  expect_equal(ceomcp:::panel_weight(ds), "PONDERA_PANEL")
  res <- svy_panel_change(ds, "CAT_0_10", 1093, 1118)
  expect_equal(res$method$weight, "PONDERA_PANEL")
  expect_null(res$method$weight_note)
  # Cross-sectional analyses keep the ordinary weight.
  expect_equal(ceomcp:::detect_weight(ds), "PONDERA")
})

test_that("a 0-10 scale labelled only at its ends is analysed as a mean", {
  res <- svy_panel_change(panel_ds(), "CAT_0_10", 1093, 1151)
  expect_false(is.null(res$mean_change))
  res <- svy_panel_change(panel_ds(), "CAT_0_10", 1093, 1151, statistic = "categories", drop_dk_na = TRUE)
  expect_length(res$categories, 11)
})

test_that("paired change in categories gives shares, changes and transitions", {
  # "Prefer not to answer" (9999) stays a category unless dropped, as in frequencies.
  res <- svy_panel_change(panel_ds(), "ACORD", 1093, 1151)
  expect_true(9999 %in% vapply(res$categories, `[[`, numeric(1), "code"))
  res <- svy_panel_change(panel_ds(), "ACORD", 1093, 1151, drop_dk_na = TRUE)
  expect_equal(vapply(res$categories, `[[`, numeric(1), "code"), c(1, 2))
  expect_equal(sum(vapply(res$categories, `[[`, numeric(1), "percent_from")), 100, tolerance = 0.02)
  changes <- vapply(res$categories, `[[`, numeric(1), "change")
  expect_equal(sum(changes), 0, tolerance = 0.02)
  expect_equal(changes[1], res$categories[[1]]$percent_to - res$categories[[1]]$percent_from, tolerance = 0.02)
  first <- res$transitions[[1]]
  expect_equal(sum(vapply(first$percent_to, `[[`, numeric(1), "percent")), 100, tolerance = 0.02)
  expect_true(any(grepl("don't know", vapply(res$method$excluded_answers, `[[`, "", "reason"))))
})

test_that("panel change blocks what cannot be compared", {
  ds <- panel_ds()
  expect_error(svy_panel_change(ds, "CAT_0_10", 1093, 1093), "two different waves")
  expect_error(svy_panel_change(ds, "CAT_0_10", 1093, 2000), "Wave 2000 is not")
  expect_error(svy_panel_change(ds, "ACORD", 1093, 1118), "nothing to compare")
  not_panel <- as_ceo_dataset(make_panel(), "1093", "Una onada")
  expect_error(svy_panel_change(not_panel, "CAT_0_10", 1093, 1118), "not a panel")
})

test_that("filters in a panel change apply to the later interview", {
  data <- make_panel()
  res <- svy_panel_change(panel_ds(), "CAT_0_10", 1093, 1151, filters = "SEXE=2")
  later <- data[data$REO == 1151 & codes(data$SEXE) == 2, ]
  expect_lte(res$sample$in_both_waves, nrow(later))
  expect_equal(res$method$filters[[1]]$applied_to, "later wave")
})
