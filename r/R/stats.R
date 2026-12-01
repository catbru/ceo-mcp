# Design-based estimates with the survey package.
#
# Case selection follows prepare() in the Python server's stats.py, so point
# estimates and bases match those of ceo_frequencies, ceo_crosstab and
# ceo_summarize. What R adds is variance estimation: standard errors,
# confidence intervals and design effects by Taylor linearisation, the
# Rao-Scott test for crosstabs and a Wald test for differences in means.
# Without cluster and strata variables the design is treated as weighted
# simple random sampling; the register does not publish design variables for
# most studies, so standard errors are then likely to be too small.

parse_codes <- function(spec) {
  if (is.null(spec) || length(spec) == 0 || identical(spec, "")) {
    return(list())
  }
  if (is.list(spec)) {
    return(lapply(spec, as.numeric))
  }
  parts <- trimws(strsplit(spec, ";", fixed = TRUE)[[1]])
  out <- list()
  for (part in parts[nzchar(parts)]) {
    kv <- strsplit(part, "=", fixed = TRUE)[[1]]
    codes <- if (length(kv) == 2) suppressWarnings(as.numeric(trimws(strsplit(kv[2], ",", fixed = TRUE)[[1]])))
    if (length(kv) != 2 || !length(codes) || anyNA(codes)) {
      blocked("Could not read '%s'. Use the form \"VAR=1,2; OTHER=3\".", part)
    }
    out[[trimws(kv[1])]] <- codes
  }
  out
}

resolve_weight <- function(ds, weight) {
  if (is.null(weight) || tolower(weight) == "auto") {
    return(detect_weight(ds))
  }
  if (tolower(weight) %in% c("none", "unweighted", "")) {
    return(NULL)
  }
  resolve_var(ds, weight, "weight")
}

prepare <- function(ds, variables, weight = "auto", filters = NULL, drop_dk_na = FALSE,
                    exclude_codes = NULL, keep_declared_missing = FALSE,
                    cluster = NULL, strata = NULL) {
  df <- ds$data
  weight_var <- resolve_weight(ds, weight)
  mask <- rep(TRUE, nrow(df))
  method <- list(
    reo = ds$reo,
    study = ds$title,
    file = ds$url,
    weight = if (is.null(weight_var)) "none (unweighted)" else weight_var,
    rows_in_file = nrow(df)
  )

  applied <- list()
  filters <- parse_codes(filters)
  for (name in names(filters)) {
    var <- resolve_var(ds, name, "filter")
    codes <- filters[[name]]
    mask <- mask & codes_of(df[[var]]) %in% codes
    labels <- value_labels(df[[var]])
    applied[[length(applied) + 1]] <- list(
      variable = var, keep_codes = codes, labels = unname(labels[format_code(codes)])
    )
  }
  if (length(applied)) {
    method$filters <- applied
    method$rows_after_filters <- sum(mask)
  }

  excludes <- parse_codes(exclude_codes)
  names(excludes) <- vapply(names(excludes), function(n) resolve_var(ds, n, "exclude_codes"), character(1))

  exclusions <- list()
  add_exclusion <- function(hit, ...) {
    n <- sum(mask & hit)
    if (n) exclusions[[length(exclusions) + 1]] <<- c(list(...), n = n)
    mask <<- mask & !hit
  }
  for (var in variables) {
    x <- df[[var]]
    v <- codes_of(x)
    add_exclusion(is.na(v), variable = var, reason = "system missing")
    if (!keep_declared_missing) {
      add_exclusion(is_declared_missing(x), variable = var, reason = "declared missing in SPSS file")
    }
    if (drop_dk_na) {
      labels <- value_labels(x)
      dk <- labels[is_dk_na_label(labels)]
      if (length(dk)) {
        add_exclusion(v %in% as.numeric(names(dk)),
          variable = var, reason = "don't know / no answer",
          codes = as.numeric(names(dk)), labels = unname(dk)
        )
      }
    }
    if (!is.null(excludes[[var]])) {
      add_exclusion(v %in% excludes[[var]], variable = var, reason = "excluded by request", codes = excludes[[var]])
    }
  }
  if (length(exclusions)) method$excluded <- exclusions
  method$dk_na_dropped <- drop_dk_na
  method$declared_missing_kept <- keep_declared_missing

  w <- if (is.null(weight_var)) rep(1, nrow(df)) else codes_of(df[[weight_var]])
  bad <- is.na(w) | w < 0
  if (any(mask & bad)) method$rows_with_invalid_weight_dropped <- sum(mask & bad)
  mask <- mask & !bad
  if (!any(mask)) {
    stop("No cases remain after filters and exclusions.", call. = FALSE)
  }

  design_vars <- unique(c(variables, cluster, strata))
  design_vars <- vapply(design_vars, function(v) resolve_var(ds, v, "design"), character(1))
  data <- data.frame(lapply(df[unname(design_vars)], codes_of), check.names = FALSE)
  data$.w <- w
  data$.keep <- mask
  data <- data[!bad, , drop = FALSE]

  # The design is built on every case with a valid weight and then restricted
  # to the analysed cases, so that subgroup standard errors are domain estimates.
  old <- options(survey.lonely.psu = "adjust")
  on.exit(options(old))
  design <- survey::svydesign(
    ids = if (is.null(cluster)) ~1 else stats::reformulate(design_vars[[cluster]]),
    strata = if (is.null(strata)) NULL else stats::reformulate(design_vars[[strata]]),
    weights = ~.w, data = data, nest = TRUE
  )
  design <- subset(design, .keep)

  kept <- data[data$.keep, , drop = FALSE]
  method$base_unweighted <- nrow(kept)
  method$base_weighted <- round(sum(kept$.w), 2)
  method$design <- if (is.null(cluster) && is.null(strata)) {
    "weights only: no cluster or strata variables, treated as weighted simple random sampling"
  } else {
    paste0("clusters: ", if (is.null(cluster)) "none" else cluster, "; strata: ", if (is.null(strata)) "none" else strata)
  }
  method$variance <- paste0("Taylor linearisation (R survey ", utils::packageVersion("survey"), ")")
  list(data = kept, design = design, weight_var = weight_var, method = method)
}

numeric_var <- function(ds, name, role) {
  var <- resolve_var(ds, name, role)
  if (!is.numeric(codes_of(ds$data[[var]]))) {
    blocked("Variable '%s' is a text variable and cannot be analysed.", var)
  }
  var
}

# Design effect relative to simple random sampling of the same number of cases.
# survey's own deff is infinite on domains of a subsetted weights-only design.
design_effect <- function(se, x, w) {
  mean <- sum(w * x) / sum(w)
  var_srs <- sum(w * (x - mean)^2) / sum(w) / length(x)
  if (var_srs > 0) round(se^2 / var_srs, 3) else NA_real_
}

# Proportion of `code` in each design, with a logit interval that stays within [0, 1].
proportion <- function(design, var, code, level) {
  design <- stats::update(design, .ind = as.numeric(get(var) == code))
  m <- survey::svymean(~.ind, design)
  p <- unname(stats::coef(m))
  se <- as.numeric(survey::SE(m))
  ci <- if (p > 0 && p < 1) {
    as.numeric(stats::confint(survey::svyciprop(~.ind, design, method = "logit", level = level)))
  } else {
    c(p, p)
  }
  kept <- stats::weights(design) > 0
  list(
    percent = round(100 * p, 2),
    se = round(100 * se, 2),
    ci_low = round(100 * ci[1], 2),
    ci_high = round(100 * ci[2], 2),
    deff = design_effect(se, design$variables$.ind[kept], stats::weights(design)[kept])
  )
}

#' Weighted frequency distribution with design-based standard errors.
svy_frequencies <- function(ds, variable, conf_level = 0.95, ...) {
  var <- numeric_var(ds, variable, "row")
  p <- prepare(ds, var, ...)
  labels <- value_labels(ds$data[[var]])
  v <- p$data[[var]]
  rows <- lapply(sorted_codes(v, labels), function(code) {
    c(
      list(code = code, label = unname(labels[format_code(code)])),
      proportion(p$design, var, code, conf_level),
      list(n_unweighted = sum(v == code), n_weighted = round(sum(p$data$.w[v == code]), 2))
    )
  })
  p$method$confidence_level <- conf_level
  list(
    variable = list(name = var, label = variable_label(ds$data[[var]])),
    rows = rows,
    method = p$method
  )
}

#' Weighted crosstab with design-based percentages and the Rao-Scott test.
svy_crosstab <- function(ds, row, column, percent = c("column", "row", "total"), conf_level = 0.95, ...) {
  percent <- match.arg(percent)
  rvar <- numeric_var(ds, row, "row")
  cvar <- numeric_var(ds, column, "column")
  if (rvar == cvar) {
    blocked("Row and column variables must be different.")
  }
  p <- prepare(ds, c(rvar, cvar), ...)
  rlabels <- value_labels(ds$data[[rvar]])
  clabels <- value_labels(ds$data[[cvar]])
  rv <- p$data[[rvar]]
  cv <- p$data[[cvar]]
  rcodes <- sorted_codes(rv, rlabels)
  ccodes <- sorted_codes(cv, clabels)

  cell <- function(rc, cc) {
    in_cell <- rv == rc & cv == cc
    est <- switch(percent,
      column = proportion(subset(p$design, get(cvar) == cc), rvar, rc, conf_level),
      row = proportion(subset(p$design, get(rvar) == rc), cvar, cc, conf_level),
      total = {
        d <- stats::update(p$design, .cell = as.numeric(get(rvar) == rc & get(cvar) == cc))
        proportion(d, ".cell", 1, conf_level)
      }
    )
    c(list(column_code = cc), est, list(n_unweighted = sum(in_cell), n_weighted = round(sum(p$data$.w[in_cell]), 2)))
  }
  rows <- lapply(rcodes, function(rc) {
    list(code = rc, label = unname(rlabels[format_code(rc)]), cells = lapply(ccodes, function(cc) cell(rc, cc)))
  })
  columns <- lapply(ccodes, function(cc) {
    list(
      code = cc, label = unname(clabels[format_code(cc)]),
      base_unweighted = sum(cv == cc), base_weighted = round(sum(p$data$.w[cv == cc]), 2)
    )
  })

  out <- list(
    row_variable = list(name = rvar, label = variable_label(ds$data[[rvar]])),
    column_variable = list(name = cvar, label = variable_label(ds$data[[cvar]])),
    percentages = percent,
    columns = columns,
    rows = rows
  )
  if (length(rcodes) > 1 && length(ccodes) > 1) {
    design <- stats::update(p$design, .row = factor(get(rvar)), .col = factor(get(cvar)))
    test <- suppressWarnings(survey::svychisq(~ .row + .col, design, statistic = "F"))
    wtab <- stats::xtabs(p$data$.w ~ rv + cv)
    obs <- wtab / sum(wtab) * nrow(p$data)
    chi2 <- suppressWarnings(stats::chisq.test(obs, correct = FALSE)$statistic)
    out$association <- list(
      rao_scott_f = round(unname(test$statistic), 3),
      df_num = round(unname(test$parameter[1]), 2),
      df_den = round(unname(test$parameter[2]), 2),
      p_value = signif(unname(test$p.value), 4),
      cramers_v = round(sqrt(unname(chi2) / (nrow(p$data) * (min(dim(obs)) - 1))), 4),
      note = "Rao-Scott second-order correction; Cramer's V from weights normalised to the unweighted n."
    )
  }
  p$method$confidence_level <- conf_level
  out$method <- p$method
  out
}

#' Weighted mean with confidence interval, optionally by group, with a Wald test of equal means.
svy_mean <- function(ds, variable, by = NULL, conf_level = 0.95, drop_dk_na = TRUE, ...) {
  var <- numeric_var(ds, variable, "summary")
  gvar <- if (!is.null(by)) numeric_var(ds, by, "grouping")
  p <- prepare(ds, c(var, gvar), drop_dk_na = drop_dk_na, ...)
  formula <- stats::reformulate(var)

  summarise <- function(design, idx) {
    m <- survey::svymean(formula, design)
    se <- as.numeric(survey::SE(m))
    ci <- as.numeric(stats::confint(m, level = conf_level))
    list(
      mean = round(unname(stats::coef(m)), 4),
      se = round(se, 4),
      ci_low = round(ci[1], 4),
      ci_high = round(ci[2], 4),
      deff = design_effect(se, p$data[[var]][idx], p$data$.w[idx]),
      n_unweighted = sum(idx),
      n_weighted = round(sum(p$data$.w[idx]), 2)
    )
  }
  out <- list(
    variable = list(name = var, label = variable_label(ds$data[[var]])),
    overall = summarise(p$design, rep(TRUE, nrow(p$data)))
  )
  if (!is.null(gvar)) {
    glabels <- value_labels(ds$data[[gvar]])
    g <- p$data[[gvar]]
    out$by <- list(name = gvar, label = variable_label(ds$data[[gvar]]))
    out$groups <- lapply(sorted_codes(g, glabels), function(code) {
      c(list(code = code, label = unname(glabels[format_code(code)])),
        summarise(subset(p$design, get(gvar) == code), g == code))
    })
    if (length(unique(g)) > 1) {
      model <- survey::svyglm(stats::as.formula(paste0(var, " ~ factor(", gvar, ")")), p$design)
      test <- survey::regTermTest(model, stats::as.formula(paste0("~factor(", gvar, ")")))
      out$equal_means_test <- list(
        f = round(as.numeric(test$Ftest), 3),
        df_num = as.numeric(test$df),
        df_den = as.numeric(test$ddf),
        p_value = signif(as.numeric(test$p), 4),
        note = "Design-based Wald test that all group means are equal."
      )
    }
  }
  if (length(attr(ds$data[[var]], "labels", exact = TRUE))) {
    out$warning <- paste(
      "This variable has value labels. Check that codes such as 'no ho sap' or 'no contesta'",
      "are excluded (drop_dk_na=true or exclude_codes) before interpreting means."
    )
  }
  p$method$confidence_level <- conf_level
  out$method <- p$method
  out
}
