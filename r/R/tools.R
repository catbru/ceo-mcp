# MCP tools and server entry point.

WORKFLOW <- paste(
  "Find the study, read the questionnaire and look up variable names and codes",
  "with the ceo server (ceo_search_studies, ceo_list_merged_datasets, ceo_read_document,",
  "ceo_list_variables, ceo_describe_variables) before calling this tool. Report the REO",
  "number or merged dataset, weight, base, design and confidence level from the",
  "'method' block with any figure."
)

READ_ONLY <- list(read_only_hint = TRUE, idempotent_hint = TRUE, open_world_hint = TRUE)

common_arguments <- function() {
  list(
    reo = ellmer::type_string(
      "REO number, e.g. \"1169\", or a merged dataset id such as \"bop_presencial\"."
    ),
    weight = ellmer::type_string(
      "\"auto\" (default: detect the weight variable, e.g. PONDERA), \"none\" for unweighted, or a variable name.",
      required = FALSE
    ),
    filters = ellmer::type_string(
      "Keep only cases with these codes, written as \"VAR=code,code; VAR2=code\", e.g. \"EDAT_GR=1,2; SEXE=2\".",
      required = FALSE
    ),
    drop_dk_na = ellmer::type_boolean("Exclude categories labelled as \"no ho sap\" / \"no contesta\".", required = FALSE),
    exclude_codes = ellmer::type_string(
      "Further codes to exclude, in the same form as filters, e.g. \"P29=98,99\".",
      required = FALSE
    ),
    keep_declared_missing = ellmer::type_boolean("Keep values declared missing in the SPSS file.", required = FALSE),
    cluster = ellmer::type_string(
      paste(
        "Primary sampling unit variable. \"auto\" (default) uses SECCIO_TEORICA or ID_RUTA when every",
        "analysed case has one; \"none\" ignores clustering; or a variable name."
      ),
      required = FALSE
    ),
    strata = ellmer::type_string(
      "Stratum variable. \"auto\" (default) uses CLUSTER_24 or CLUSTER_21 when every analysed case has one; \"none\"; or a variable name.",
      required = FALSE
    ),
    conf_level = ellmer::type_number("Confidence level for intervals (default 0.95).", required = FALSE),
    file_index = ellmer::type_integer("Microdata file (1-5) when a study has several; default picks the .sav file.", required = FALSE)
  )
}

# Turn errors into tool results flagged as errors, so the model can read the
# BLOCKED message and act on it.
run_tool <- function(expr) {
  tryCatch(expr, error = function(e) ellmer::ContentToolResult(error = conditionMessage(e)))
}

tool_frequencies <- function(reo, variable, weight = "auto", filters = NULL, drop_dk_na = FALSE,
                             exclude_codes = NULL, keep_declared_missing = FALSE, cluster = "auto",
                             strata = "auto", conf_level = 0.95, file_index = NULL) {
  run_tool(svy_frequencies(
    load_study(reo, file_index), variable,
    conf_level = conf_level, weight = weight, filters = filters, drop_dk_na = drop_dk_na,
    exclude_codes = exclude_codes, keep_declared_missing = keep_declared_missing,
    cluster = cluster, strata = strata
  ))
}

tool_crosstab <- function(reo, row, column, percent = "column", weight = "auto", filters = NULL,
                          drop_dk_na = FALSE, exclude_codes = NULL, keep_declared_missing = FALSE,
                          cluster = "auto", strata = "auto", conf_level = 0.95, file_index = NULL) {
  run_tool(svy_crosstab(
    load_study(reo, file_index), row, column,
    percent = percent, conf_level = conf_level, weight = weight, filters = filters,
    drop_dk_na = drop_dk_na, exclude_codes = exclude_codes,
    keep_declared_missing = keep_declared_missing, cluster = cluster, strata = strata
  ))
}

tool_mean <- function(reo, variable, by = NULL, weight = "auto", filters = NULL, drop_dk_na = TRUE,
                      exclude_codes = NULL, keep_declared_missing = FALSE, cluster = "auto",
                      strata = "auto", conf_level = 0.95, file_index = NULL) {
  run_tool(svy_mean(
    load_study(reo, file_index), variable,
    by = by, conf_level = conf_level, drop_dk_na = drop_dk_na, weight = weight, filters = filters,
    exclude_codes = exclude_codes, keep_declared_missing = keep_declared_missing,
    cluster = cluster, strata = strata
  ))
}

tool_trend <- function(reo, variable, wave = NULL, weight = "auto", filters = NULL, drop_dk_na = FALSE,
                       exclude_codes = NULL, keep_declared_missing = FALSE, cluster = "auto",
                       strata = "auto", conf_level = 0.95, file_index = NULL) {
  run_tool(svy_trend(
    load_study(reo, file_index), variable,
    wave = wave, conf_level = conf_level, filters = filters, weight = weight, drop_dk_na = drop_dk_na,
    exclude_codes = exclude_codes, keep_declared_missing = keep_declared_missing,
    cluster = cluster, strata = strata
  ))
}

#' The MCP tools of the R server, as ellmer tool definitions.
ceo_tools <- function() {
  annotations <- do.call(ellmer::tool_annotations, READ_ONLY)
  list(
    ellmer::tool(
      tool_frequencies,
      name = "ceo_svy_frequencies",
      description = paste(
        "Weighted frequency distribution of one variable in a CEO study or merged dataset, with",
        "design-based standard errors, confidence intervals (logit) and design effects for each category.",
        WORKFLOW
      ),
      arguments = c(list(variable = ellmer::type_string("Variable name.")), common_arguments()),
      annotations = annotations
    ),
    ellmer::tool(
      tool_crosstab,
      name = "ceo_svy_crosstab",
      description = paste(
        "Weighted crosstab of two variables with design-based percentages, standard errors",
        "and confidence intervals for each cell, and the Rao-Scott test of independence.",
        WORKFLOW
      ),
      arguments = c(
        list(
          row = ellmer::type_string("Row variable."),
          column = ellmer::type_string("Column variable."),
          percent = ellmer::type_enum(c("column", "row", "total"), "Percentage base (default column).", required = FALSE)
        ),
        common_arguments()
      ),
      annotations = annotations
    ),
    ellmer::tool(
      tool_mean,
      name = "ceo_svy_mean",
      description = paste(
        "Weighted mean of a numeric variable (e.g. a 0-10 scale) with standard error, confidence",
        "interval and design effect, optionally by groups with a design-based test that all group",
        "means are equal. Don't-know and no-answer codes are excluded by default.",
        WORKFLOW
      ),
      arguments = c(
        list(
          variable = ellmer::type_string("Numeric variable."),
          by = ellmer::type_string("Optional grouping variable.", required = FALSE)
        ),
        common_arguments()
      ),
      annotations = annotations
    ),
    ellmer::tool(
      tool_trend,
      name = "ceo_svy_trend",
      description = paste(
        "Distribution of one variable in each wave of a merged dataset (e.g. \"bop_presencial\"),",
        "with a confidence interval for every percentage. Each wave is estimated with its own",
        "design. Waves where the question was not asked are listed separately. Check that",
        "wording and codes did not change across waves before reading the series as a trend.",
        WORKFLOW
      ),
      arguments = c(
        list(
          variable = ellmer::type_string("Variable name."),
          wave = ellmer::type_string("Variable identifying waves; default REO.", required = FALSE)
        ),
        common_arguments()
      ),
      annotations = annotations
    )
  )
}

#' Run the R server over stdio (default) or HTTP.
serve <- function(type = c("stdio", "http"), ...) {
  mcptools::mcp_server(tools = ceo_tools(), type = match.arg(type), session_tools = FALSE, ...)
}
