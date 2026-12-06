# Change within the same people between two waves of the panel.
#
# Only respondents interviewed in both waves, with a valid answer in both, are
# compared. The weight is the file's panel weight when it has one; otherwise
# the cross-sectional weight of the later wave, which does not correct for
# panel attrition.

#' Paired change of one variable between two waves of a panel file.
#'
#' `statistic` "mean" gives the mean change with its standard error;
#' "categories" gives the change in the share of each category and the
#' transitions between categories. "auto" picks "mean" for scales with more
#' than seven answer codes.
svy_panel_change <- function(ds, variable, wave_from, wave_to, statistic = c("auto", "mean", "categories"),
                             wave = NULL, weight = "auto", filters = NULL, drop_dk_na = NULL,
                             exclude_codes = NULL, keep_declared_missing = FALSE, conf_level = 0.95) {
  statistic <- match.arg(statistic)
  pid <- panel_id(ds)
  if (is.null(pid)) {
    blocked(
      "%s is not a panel: no variable identifies the same respondent across waves (%s). Use ceo_compare to compare independent waves.",
      source_label(ds), paste(PANEL_ID_VARIABLES, collapse = ", ")
    )
  }
  var <- numeric_var(ds, variable, "compared")
  wvar <- if (is.null(wave)) "REO" else resolve_var(ds, wave, "wave")
  from <- as_codes(wave_from, "wave_from")[1]
  to <- as_codes(wave_to, "wave_to")[1]
  if (is.na(from) || is.na(to) || from == to) {
    blocked("Give two different waves in wave_from and wave_to.")
  }
  labels <- value_labels(ds, var)
  answers <- setdiff(as.numeric(names(labels)), as.numeric(names(non_answer_codes(labels))))
  # Scales labelled only at their ends (0 and 10) count by their span.
  if (statistic == "auto") {
    wide <- length(answers) > 7 || (length(answers) >= 2 && diff(range(answers)) >= 7)
    statistic <- if (!length(answers) || wide) "mean" else "categories"
  }
  drop_dk_na <- drop_dk_na %||% (statistic == "mean")

  weight_var <- if (is.null(weight) || identical(tolower(weight), "auto")) panel_weight(ds) %||% detect_weight(ds) else resolve_weight(ds, weight)
  filters <- parse_codes(filters)
  names(filters) <- vapply(names(filters), function(n) analytic_var(ds, n, "a filter"), character(1))
  excludes <- parse_codes(exclude_codes)
  names(excludes) <- vapply(names(excludes), function(n) resolve_var(ds, n, "exclude_codes"), character(1))
  df <- ds_frame(ds, c(var, pid, wvar, names(filters), weight_var))

  waves <- codes_of(df[[wvar]])
  available <- sort(unique(waves[!is.na(waves)]))
  for (w in c(from, to)) {
    if (!w %in% available) blocked("Wave %s is not in %s. Waves: %s.", format_code(w), wvar, paste(format_code(available), collapse = ", "))
  }
  id <- as.character(codes_of(df[[pid]]))
  v <- codes_of(df[[var]])
  exclusions <- value_exclusions(ds, var, v, drop_dk_na, keep_declared_missing, excludes[[var]])
  valid <- !excluded_any(exclusions, length(v))
  keep_filter <- rep(TRUE, ds$n_rows)
  for (f in names(filters)) keep_filter <- keep_filter & codes_of(df[[f]]) %in% filters[[f]]
  w_all <- if (is.null(weight_var)) rep(1, ds$n_rows) else codes_of(df[[weight_var]])

  in_from <- which(waves %in% from & !is.na(id))
  in_to <- which(waves %in% to & !is.na(id))
  if (anyDuplicated(id[in_from]) || anyDuplicated(id[in_to])) {
    blocked("%s repeats within a wave, so respondents cannot be matched between waves.", pid)
  }
  # Filters and the weight apply to the later interview.
  in_to_kept <- in_to[keep_filter[in_to]]
  both <- intersect(id[in_from], id[in_to_kept])
  i0 <- in_from[match(both, id[in_from])]
  i1 <- in_to_kept[match(both, id[in_to_kept])]
  ok <- valid[i0] & valid[i1] & !is.na(w_all[i1]) & w_all[i1] > 0
  data <- data.frame(y0 = v[i0][ok], y1 = v[i1][ok], .w = w_all[i1][ok])
  n <- nrow(data)

  sample <- list(
    respondents_in_wave_from = length(in_from), respondents_in_wave_to = length(in_to),
    in_both_waves = length(both), with_valid_answers_in_both = n
  )
  if (n < 2) {
    blocked("Only %d respondents have valid answers in both waves; nothing to compare.", n)
  }
  if (statistic == "mean") check_mean_codes(ds, var, c(data$y0, data$y1))

  design <- survey::svydesign(ids = ~1, weights = ~.w, data = data)
  df_design <- survey::degf(design)
  crit <- stats::qt(1 - (1 - conf_level) / 2, df_design)
  paired <- function(expr, scale, digits) {
    design <- stats::update(design, .d = eval(expr, data))
    m <- survey::svymean(~.d, design)
    est <- unname(stats::coef(m))
    se <- as.numeric(survey::SE(m))
    list(
      change = round(scale * est, digits), se = round(scale * se, digits),
      ci_low = round(scale * (est - crit * se), digits), ci_high = round(scale * (est + crit * se), digits),
      p_value = if (se > 0) signif(2 * stats::pt(-abs(est / se), df_design), 4)
    )
  }
  wmean <- function(x) sum(data$.w * x) / sum(data$.w)

  out <- list(
    variable = list(name = var, label = variable_label(ds, var)),
    panel_id = pid,
    waves = list(from = from, to = to, wave_variable = wvar),
    sample = sample
  )
  if (statistic == "mean") {
    est <- c(
      list(mean_from = round(wmean(data$y0), 4), mean_to = round(wmean(data$y1), 4)),
      paired(quote(y1 - y0), 1, 4)
    )
    out$mean_change <- apply_base_rule(est, n, c("mean_from", "mean_to", "change", "se", "ci_low", "ci_high", "p_value"))
  } else {
    codes <- sorted_codes(c(data$y0, data$y1), labels)
    out$categories <- lapply(codes, function(code) {
      est <- c(
        list(percent_from = round(100 * wmean(data$y0 == code), 2), percent_to = round(100 * wmean(data$y1 == code), 2)),
        paired(bquote(as.numeric(y1 == .(code)) - as.numeric(y0 == .(code))), 100, 2)
      )
      c(
        list(code = code, label = unname(labels[format_code(code)])),
        apply_base_rule(est, n, c("percent_from", "percent_to", "change", "se", "ci_low", "ci_high", "p_value"))
      )
    })
    out$change_note <- "change, se and the interval are in percentage points (later wave minus earlier wave)."
    if (n >= suppress_base()) {
      out$transitions <- lapply(codes, function(a) {
        rows <- data$y0 == a
        list(
          from = a, n_unweighted = sum(rows),
          percent_to = if (sum(rows) >= suppress_base()) {
            lapply(codes, function(b) list(to = b, percent = round(100 * sum(data$.w[rows & data$y1 == b]) / sum(data$.w[rows]), 2)))
          },
          suppressed = if (sum(rows) < suppress_base()) sprintf("base below %d cases", suppress_base())
        )
      })
      out$transitions_note <- "For respondents in each category in the earlier wave, the weighted distribution in the later wave."
    }
  }
  excluded <- Filter(function(e) e$n > 0, lapply(exclusions, function(e) {
    c(e[setdiff(names(e), "hit")], list(n = sum(e$hit[c(i0, i1)] & !is.na(e$hit[c(i0, i1)]))))
  }))
  out$method <- c(
    list(dataset = ds$reo, study = ds$title, file = ds$url),
    list(
      weight = if (is.null(weight_var)) "none (unweighted)" else weight_var,
      weight_note = if (!is.null(weight_var) && !identical(weight_var, panel_weight(ds))) {
        paste0(
          "The file has no panel weight: the cross-sectional weight of the later wave (", format_code(to),
          ") is used. It does not correct for panel attrition, so estimates describe the respondents present in both waves."
        )
      },
      filters = if (length(filters)) lapply(names(filters), function(f) list(variable = f, keep_codes = filters[[f]], applied_to = "later wave")),
      excluded_answers = if (length(excluded)) excluded,
      dk_na_dropped = drop_dk_na,
      design = "one record per respondent present in both waves; weights only (no design variables)",
      variance = paste0("Paired differences, Taylor linearisation (R survey ", utils::packageVersion("survey"), ")"),
      small_base_rule = SMALL_BASE_RULE(),
      confidence_level = conf_level
    )
  )
  out$source_note <- source_note(out$method, paste("n =", thousands(n), "persones a totes dues onades"))
  out
}
