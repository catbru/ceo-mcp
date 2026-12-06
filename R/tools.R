# MCP tools.
#
# mcptools does not let a server send its own instructions to the client, so
# the recommended workflow is repeated in the descriptions of the tools that
# start and end it.

WORKFLOW <- paste(
  "Workflow: find studies with ceo_search_studies (or merged files with ceo_list_merged_datasets),",
  "read question wording with ceo_read_document, find variables with ceo_list_variables and their",
  "codes with ceo_describe_variables, then analyse. Report the REO number or merged dataset,",
  "weight, base (n), design and confidence level from the 'method' block with any figure.",
  "Labels are in Catalan, as published. The merged files are harmonised by the CEO: the same names",
  "and codes in every wave. For any question about more than one wave of a series, use the merged file",
  "(ceo_trend, ceo_compare with by=\"REO\"); names and codes can differ between single-study files.",
  "Variables ending in _R are recoded versions (grouped categories) of the variable without the suffix;",
  "check which one the published tables use. Missing-value codes labelled \"Valor perdut per ...\"",
  "(1111-9999) are recognised and excluded automatically.",
  "Charts and tables: use the estimates and intervals the tools return; never recompute them from the",
  "microdata, which would lose the weights, the design and the missing-value exclusions. Keep the",
  "category order given; show the confidence intervals (error bars or bands); mark or leave out",
  "estimates with low_base or suppressed; place waves on a time axis by fieldwork_start (or the",
  "wave's year and month) when given; do not join waves listed in waves_without_data. Print the",
  "result's source_note under the chart or table, translated if the user writes in another language."
)

READ_ONLY <- list(read_only_hint = TRUE, idempotent_hint = TRUE, open_world_hint = TRUE)

# Drop empty fields so that the JSON sent to the client has no nulls or {}.
compact <- function(x) {
  if (!is.list(x) || inherits(x, "data.frame")) {
    return(x)
  }
  x <- lapply(x, compact)
  keep <- !vapply(x, is.null, logical(1))
  out <- x[keep]
  if (!is.null(names(x))) names(out) <- names(x)[keep]
  out
}

# Turn errors into tool results flagged as errors, so the model can read the
# BLOCKED message and act on it.
run_tool <- function(expr) {
  tryCatch(compact(expr), error = function(e) ellmer::ContentToolResult(error = conditionMessage(e)))
}

analysis_arguments <- function() {
  list(
    reo = ellmer::type_string("REO number, e.g. \"1169\", or a merged dataset id such as \"bop_presencial\"."),
    weight = ellmer::type_string(
      "\"auto\" (default: detect the weight variable, e.g. PONDERA), \"none\" for unweighted, or a variable name.",
      required = FALSE
    ),
    filters = ellmer::type_string(
      "Keep only cases with these codes, written as \"VAR=code,code; VAR2=code\", e.g. \"EDAT_GR=1,2; SEXE=2\" or \"REO=1169\".",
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

# ----------------------------------------------------------------- studies

tool_search_studies <- function(query = NULL, collection = NULL, descriptor = NULL, year_from = NULL,
                                year_to = NULL, methodology = NULL, has_microdata = NULL,
                                ceo_own_only = FALSE, promoter = NULL, order = NULL,
                                limit = 20, offset = 0, alternative_queries = NULL) {
  run_tool({
    limit <- max(1, min(as.integer(limit), 100))
    offset <- max(0, as.integer(offset))
    local <- local_search(
      query, collection, descriptor, year_from, year_to, methodology, has_microdata, ceo_own_only, promoter,
      order = order, limit = limit, offset = offset, alternative_queries = alternative_queries
    )
    if (!is.null(local)) {
      return(c(local, list(source = REGISTRY_PUBLIC_URL)))
    }
    # Without the local copy, the API's literal search is the fallback.
    if (is.null(order) || identical(order, "relevance")) order <- "newest"
    base <- build_search_query(query, collection, descriptor, year_from, year_to, methodology, has_microdata, ceo_own_only, promoter)
    rows <- register_query(c(base, list(
      `$select` = SEARCH_FIELDS,
      `$order` = paste0("data_d_alta_al_reo ", if (order == "oldest") "ASC" else "DESC", ", reo"),
      `$limit` = limit, `$offset` = offset
    )))
    count <- register_query(c(base, list(`$select` = "count(reo) AS n")))
    total <- if (length(count)) as.integer(count[[1]]$n) else NA_integer_
    studies <- lapply(rows, function(r) summary_row(study_from_record(r)))
    out <- list(
      total_matches = total, returned = length(studies), offset = offset, studies = studies, query = base,
      search = list(mode = "register API, literal match (the local copy of the register could not be loaded): accents and word forms must match exactly"),
      source = REGISTRY_PUBLIC_URL
    )
    if (length(unlist(alternative_queries))) {
      out$search$alternative_queries <- "ignored: only the local copy of the register can combine several queries; search them one by one"
    }
    if (!is.na(total) && offset + length(studies) < total) out$next_offset <- offset + length(studies)
    if (identical(total, 0L)) out$note <- NO_RESULTS_NOTE
    out
  })
}

tool_get_study <- function(reos) {
  run_tool({
    if (!length(reos)) blocked("Provide at least one REO number.")
    results <- lapply(utils::head(reos, 20), function(r) tryCatch(get_study(r), error = function(e) e))
    ok <- !vapply(results, inherits, logical(1), "error")
    errors <- lapply(which(!ok), function(i) list(reo = reos[[i]], error = conditionMessage(results[[i]])))
    if (!any(ok)) stop(paste(vapply(errors, `[[`, "", "error"), collapse = "; "), call. = FALSE)
    studies <- lapply(results[ok], function(s) {
      merged <- tryCatch(merged_containing(s$reo), error = function(e) list())
      if (length(merged)) {
        s$in_merged_datasets <- merged
        s$in_merged_note <- "This wave is also in these harmonised merged files: use the id with the filter shown, e.g. for trends."
      }
      s$source <- list(register = "Registre d'Estudis d'Opinió (REO), Centre d'Estudis d'Opinió", dataset_url = REGISTRY_PUBLIC_URL, reo = s$reo)
      s
    })
    if (length(errors)) list(studies = studies, errors = errors) else list(studies = studies)
  })
}

tool_read_document <- function(reo, document = "questionari_1", search = NULL, start_page = 1, max_chars = 12000) {
  run_tool({
    doc <- document_pages(reo, document)
    base <- list(reo = doc$study$reo, title = doc$study$title, document = document, url = doc$url, format = doc$format)
    out <- if (!is.null(search)) {
      c(base, list(search = search, pages_total = length(doc$pages), hits = search_pages(doc$pages, search)))
    } else {
      c(base, read_pages(doc$pages, as.integer(start_page), max(1000, min(as.integer(max_chars), 40000))))
    }
    if (identical(doc$format, "pdf")) out$tables_warning <- PDF_TABLE_WARNING
    if (doc$format %in% TABLE_FORMATS) out$layout <- "Each page holds up to 60 rows of one sheet; cells are separated by \" | \"."
    out
  })
}

tool_list_merged_datasets <- function() {
  run_tool({
    series <- merged_catalogue()
    list(
      datasets = unname(lapply(series, function(s) {
        url <- merged_files(s$id)[[1]]$url
        path <- cache_path(url)
        list(
          id = s$id, title = s$title, mode = s$mode, status = s$status,
          fieldwork_start = s$fieldwork_start, fieldwork_end = s$fieldwork_end,
          coverage = s$coverage, universe = s$universe,
          n_waves = if (length(s$waves)) length(s$waves), waves = if (length(s$waves)) I(s$waves),
          url = url, downloaded = file.exists(path),
          size_mb = if (file.exists(path)) round(file.size(path) / 2^20, 1)
        )
      })),
      harmonised = "The CEO harmonises each merged file: the same variable names and codes in every wave.",
      waves_note = "Wave lists come from the open-data catalogue and can be incomplete; the variable REO in each file is the authority.",
      source = list(catalogue = paste0("https://", REGISTRY_DOMAIN, "/d/", MERGED_SERIES_DATASET_ID), files = MERGED_PAGE_URL)
    )
  })
}

# --------------------------------------------------------------- variables

tool_list_variables <- function(reos, search = NULL, include_value_labels = FALSE, file_index = NULL, limit = 200) {
  run_tool({
    if (!length(reos)) blocked("Provide at least one REO number.")
    if (any(tolower(unlist(reos)) %in% c("all_merged", "merged", "acumulats"))) {
      return(search_all_merged(search, include_value_labels, limit))
    }
    one <- function(reo) {
      ds <- load_study(reo, file_index)
      found <- search_variables(ds, search, include_value_labels)
      list(
        source = ds$reo, merged = ds$merged, title = ds$title, file = ds$url,
        n_rows = ds$n_rows, n_variables = length(ds$variables),
        detected_weight = detect_weight(ds),
        other_weights = if (length(weight_candidates(ds)) > 1) vapply(weight_candidates(ds)[-1], `[[`, "", "name"),
        design_variables = if (length(design_variables(ds))) design_variables(ds),
        panel_id = panel_id(ds),
        matches = length(found),
        variables = utils::head(found, max(1, as.integer(limit))),
        notes = if (length(ds$notes)) ds$notes
      )
    }
    results <- lapply(utils::head(reos, 10), function(r) tryCatch(one(r), error = function(e) e))
    ok <- !vapply(results, inherits, logical(1), "error")
    errors <- lapply(which(!ok), function(i) list(reo = reos[[i]], error = conditionMessage(results[[i]])))
    if (!any(ok)) stop(paste(vapply(errors, `[[`, "", "error"), collapse = "; "), call. = FALSE)
    if (length(errors)) list(studies = results[ok], errors = errors) else list(studies = results[ok])
  })
}

tool_describe_variables <- function(reo, variables, file_index = NULL) {
  run_tool({
    ds <- load_study(reo, file_index)
    resolved <- lapply(variables, function(v) tryCatch(resolve_var(ds, v, "described"), error = function(e) NULL))
    found <- !vapply(resolved, is.null, logical(1))
    out <- list(source = ds$reo, title = ds$title, variables = lapply(unlist(resolved[found]), function(v) describe_variable(ds, v)))
    if (any(!found)) {
      missing <- variables[!found]
      out$not_found <- I(missing)
      similar <- Filter(length, stats::setNames(lapply(missing, function(v) similar_variables(ds, v)), missing))
      if (length(similar)) out$similar_names <- similar
      out$hint <- "Use ceo_list_variables with a search term to find the exact names."
    }
    out
  })
}

# ---------------------------------------------------------------- analysis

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

tool_summarize <- function(reo, variable = NULL, by = NULL, index_variables = NULL, index_reverse = NULL,
                           index_min_valid = NULL, weight = "auto", filters = NULL, drop_dk_na = TRUE,
                           exclude_codes = NULL, keep_declared_missing = FALSE, cluster = "auto",
                           strata = "auto", conf_level = 0.95, file_index = NULL) {
  run_tool({
    index <- if (length(index_variables)) {
      list(variables = index_variables, reverse = index_reverse, min_valid = index_min_valid, name = variable)
    }
    svy_mean(
      load_study(reo, file_index), if (is.null(index)) variable,
      by = by, conf_level = conf_level, drop_dk_na = drop_dk_na, index = index, weight = weight,
      filters = filters, exclude_codes = exclude_codes, keep_declared_missing = keep_declared_missing,
      cluster = cluster, strata = strata
    )
  })
}

tool_compare <- function(reo, variable, by, statistic = "proportion", codes = NULL, groups = NULL,
                         reference = NULL, weight = "auto", filters = NULL, drop_dk_na = NULL,
                         exclude_codes = NULL, keep_declared_missing = FALSE, cluster = "auto",
                         strata = "auto", conf_level = 0.95, file_index = NULL) {
  run_tool(svy_compare(
    load_study(reo, file_index), variable, by,
    statistic = statistic, codes = codes, groups = groups, reference = reference, conf_level = conf_level,
    drop_dk_na = drop_dk_na, filters = filters, weight = weight, exclude_codes = exclude_codes,
    keep_declared_missing = keep_declared_missing, cluster = cluster, strata = strata
  ))
}

tool_panel_change <- function(reo, variable, wave_from, wave_to, statistic = "auto", weight = "auto",
                              filters = NULL, drop_dk_na = NULL, exclude_codes = NULL,
                              keep_declared_missing = FALSE, conf_level = 0.95) {
  run_tool(svy_panel_change(
    load_study(reo), variable, wave_from, wave_to,
    statistic = statistic, weight = weight, filters = filters, drop_dk_na = drop_dk_na,
    exclude_codes = exclude_codes, keep_declared_missing = keep_declared_missing, conf_level = conf_level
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

tool_loaded_datasets <- function() {
  run_tool(list(
    datasets = lapply(.datasets$items, function(ds) {
      list(
        source = ds$reo, merged = ds$merged, title = ds$title, file = ds$url, n_rows = ds$n_rows,
        n_variables = length(ds$variables), columns_in_memory = length(ds$loaded)
      )
    }) |> unname(),
    cache_dir = cache_dir()
  ))
}

tool_search_questions <- function(query = NULL, alternative_queries = NULL, reos = NULL, limit = 20, offset = 0) {
  run_tool(search_questions(query, alternative_queries, reos, limit, offset))
}

#' The MCP tools of the server, as ellmer tool definitions.
ceo_tools <- function() {
  annotations <- do.call(ellmer::tool_annotations, READ_ONLY)
  tool <- function(fun, name, description, arguments = list()) {
    ellmer::tool(fun, name = name, description = description, arguments = arguments, annotations = annotations)
  }
  list(
    tool(
      tool_search_studies, "ceo_search_studies",
      paste(
        "Search the Registre d'Estudis d'Opinió (REO) of the Centre d'Estudis d'Opinió (CEO,",
        "Generalitat de Catalunya): metadata for every registered opinion study, with links to its",
        "documents and, where published, its anonymised microdata. The search covers study titles,",
        "objectives, summaries and descriptors and, for studies with SPSS microdata (about 270), the labels",
        "of their questions; it ignores accents and word endings and adds Catalan, Spanish and English",
        "synonyms. A study found through its questions lists up to three in matched_questions; a match in",
        "the title or descriptors counts more than matching questions. The matching is by words, not by",
        "meaning: for a topic, pass alternative_queries with other ways the register may describe it. Each",
        "result's found_by lists the queries that found it. No match does not mean a topic was never",
        "asked: older studies without",
        "microdata are searched by their description only. Use ceo_search_questions to list the matching",
        "questions of each study, or ceo_list_variables(reos=[\"all_merged\"]) for the variables in",
        "downloaded merged files.", WORKFLOW
      ),
      list(
        query = ellmer::type_string(paste(
          "Words to search, in Catalan, Spanish or English, e.g. \"independència\", \"vivienda\",",
          "\"climate change\", \"BOP 2025\"."
        ), required = FALSE),
        alternative_queries = ellmer::type_array(ellmer::type_string(), paste(
          "Up to 6 reformulations of the query, searched as well; studies found by several rank higher.",
          "Use them for any topical search: synonyms, broader and narrower terms, related concepts, and the",
          "study series that usually ask about the topic, mostly in Catalan, the language of the register.",
          "E.g. for \"racisme\": [\"discriminació\", \"xenofòbia\", \"immigració\", \"convivència\"];",
          "for \"independència\": [\"Baròmetre d'Opinió Política\", \"relacions Catalunya Espanya\", \"autodeterminació\"].",
          "Not needed for exact searches such as \"BOP 2025\"."
        ), required = FALSE),
        collection = ellmer::type_string(paste(
          "CEO collection: Baròmetres (BOP), Òmnibus, Sociopolítics, Informes, Valoracions del Govern, Debats,",
          "Valors, Metodològic, Longitudinals, or \"Resta d'estudis de la Generalitat\". Accents and case are ignored."
        ), required = FALSE),
        descriptor = ellmer::type_string("Thematic area substring, e.g. \"Política\", \"Salut\".", required = FALSE),
        year_from = ellmer::type_integer("First fieldwork year.", required = FALSE),
        year_to = ellmer::type_integer("Last fieldwork year, inclusive.", required = FALSE),
        methodology = ellmer::type_enum(c("quantitativa", "qualitativa", "mixta"), "Methodology.", required = FALSE),
        has_microdata = ellmer::type_boolean("true to return only studies with downloadable microdata.", required = FALSE),
        ceo_own_only = ellmer::type_boolean("true to exclude studies commissioned by other Generalitat units.", required = FALSE),
        promoter = ellmer::type_string("Substring of the promoting department or unit.", required = FALSE),
        order = ellmer::type_enum(
          c("relevance", "newest", "oldest"),
          "Order of results: relevance (default with a query), or registration date (default newest).",
          required = FALSE
        ),
        limit = ellmer::type_integer("Maximum results, 1 to 100 (default 20).", required = FALSE),
        offset = ellmer::type_integer("Offset for pagination.", required = FALSE)
      )
    ),
    tool(
      tool_search_questions, "ceo_search_questions",
      paste(
        "Find variables by their SPSS labels across the individual studies in the question catalogue (every",
        "study that publishes an SPSS file; downloaded on first use, catalogue.published.built_at gives its date).",
        "Results include the REO, variable, microdata file and file_index.",
        "Labels are not necessarily the exact questionnaire wording; check ceo_read_document before quoting.",
        "For a trend across waves, use a matching variable from a CEO merged dataset if available.",
        "If the merged variable is not already known, use ceo_list_variables on the relevant merged dataset",
        "before downloading individual waves, then use ceo_trend with the merged variable name.",
        "Counts are unique matching REOs and matching labels in the indexed scope, not an exhaustive count",
        "of how many times the CEO asked the question. With REOs and no query, browse their indexed labels."
      ),
      list(
        query = ellmer::type_string("Words to search in names and labels, e.g. \"valoració del govern\".", required = FALSE),
        alternative_queries = ellmer::type_array(
          ellmer::type_string(), "Up to six alternative phrasings, preferably in Catalan.",
          required = FALSE
        ),
        reos = ellmer::type_array(ellmer::type_string(), "Restrict the search to these REO numbers.", required = FALSE),
        limit = ellmer::type_integer("Maximum results, 1 to 100 (default 20).", required = FALSE),
        offset = ellmer::type_integer("Offset for pagination.", required = FALSE)
      )
    ),
    tool(
      tool_get_study, "ceo_get_study",
      paste(
        "Full register record for one or more studies: fieldwork, universe, sample, sampling error, promoter,",
        "summary, links to every document and microdata file, and the harmonised merged files that also hold",
        "the study (in_merged_datasets, with the filter that selects its wave)."
      ),
      list(reos = ellmer::type_array(ellmer::type_string(), "REO numbers, e.g. [\"1169\"] or [\"REO1167\", \"1169\"]. Up to 20."))
    ),
    tool(
      tool_read_document, "ceo_read_document",
      paste(
        "Read the text of a study document (PDF, or .xls/.xlsx/.csv statistical tables), or search within it.",
        "Questionnaires name the variable of each question (\"Indicador: ...\"). Text extracted from a PDF does",
        "not keep table layout: values in dense numeric tables can be misaligned, so take figures from the",
        "microdata whenever they exist, or from the .xls/.csv tables. Searching long reports is reliable for",
        "locating sections."
      ),
      list(
        reo = ellmer::type_string("REO number."),
        document = ellmer::type_string(paste(
          "fitxa_tecnica, questionari_1..4, guio_1..2, informe_resultats_1..3, taules_estadistiques_1..2",
          "or altres_documents_1..3 (see ceo_get_study). Default questionari_1."
        ), required = FALSE),
        search = ellmer::type_string("Return snippets around each match (accent- and case-insensitive), e.g. \"P29\" or \"independent\".", required = FALSE),
        start_page = ellmer::type_integer("First page to return when reading.", required = FALSE),
        max_chars = ellmer::type_integer("Approximate maximum characters to return (1000 to 40000).", required = FALSE)
      )
    ),
    tool(
      tool_list_merged_datasets, "ceo_list_merged_datasets",
      paste(
        "Merged CEO microdata files, each holding several waves of a series (e.g. every face-to-face",
        "Baròmetre since 2014), from the CEO's open-data catalogue: waves (REO numbers), dates, mode of",
        "administration, universe and status. The CEO harmonises them: the same variable names and codes in",
        "every wave, so they are the right source for any question about more than one wave. They are not in",
        "the register: use the id in place of a REO number in the microdata tools. Each record keeps the REO",
        "number of its wave in the variable REO. Files are downloaded on first use (the face-to-face Baròmetre",
        "is about 250 MB) and checked daily for new versions. The longitudinal file is a panel: the same",
        "people answer several waves."
      )
    ),
    tool(
      tool_list_variables, "ceo_list_variables",
      paste(
        "List or search the variables in the microdata of one or more studies or merged datasets.",
        "Downloads the file on first use. reos=[\"all_merged\"] searches every merged file already",
        "downloaded at once, without downloading the others. Also reports the weight, other weight",
        "variables, sampling design variables and, for the panel, the respondent identifier."
      ),
      list(
        reos = ellmer::type_array(ellmer::type_string(), "REO numbers or merged dataset ids (up to 10), or [\"all_merged\"]."),
        search = ellmer::type_string("Words that must all appear in the variable name or label, e.g. \"independencia\".", required = FALSE),
        include_value_labels = ellmer::type_boolean("Also search within value labels.", required = FALSE),
        file_index = ellmer::type_integer("Microdata file (1-5) when a study has several.", required = FALSE),
        limit = ellmer::type_integer("Maximum variables returned per study (default 200).", required = FALSE)
      )
    ),
    tool(
      tool_describe_variables, "ceo_describe_variables",
      paste(
        "Variable label, value labels (codes), declared missing values and range. Value labels flagged dk_na",
        "are \"no ho sap\" / \"no contesta\" type categories; missing_type marks \"Valor perdut per ...\" codes",
        "(structural: always excluded; nonresponse: excluded with drop_dk_na). Also reports the raw or",
        "recoded (_R) version of the variable and flags direct vote intention."
      ),
      list(
        reo = ellmer::type_string("REO number or merged dataset id."),
        variables = ellmer::type_array(ellmer::type_string(), "Variable names, as returned by ceo_list_variables."),
        file_index = ellmer::type_integer("Microdata file (1-5) when a study has several.", required = FALSE)
      )
    ),
    tool(
      tool_frequencies, "ceo_frequencies",
      paste(
        "Weighted frequency distribution of one variable, with design-based standard errors, confidence",
        "intervals (logit), design effects and effective sample sizes for each category. For vote-intention",
        "variables, the result is direct intention, not the CEO's published estimate.", WORKFLOW
      ),
      c(list(variable = ellmer::type_string("Variable name.")), analysis_arguments())
    ),
    tool(
      tool_crosstab, "ceo_crosstab",
      paste(
        "Weighted crosstab of two variables with design-based percentages, standard errors and confidence",
        "intervals for each cell, column bases, and the Rao-Scott test of independence. Cells on small bases",
        "are flagged or suppressed.", WORKFLOW
      ),
      c(
        list(
          row = ellmer::type_string("Row variable."),
          column = ellmer::type_string("Column variable."),
          percent = ellmer::type_enum(c("column", "row", "total"), "Percentage base (default column).", required = FALSE)
        ),
        analysis_arguments()
      )
    ),
    tool(
      tool_summarize, "ceo_summarize",
      paste(
        "Weighted mean of a numeric variable (e.g. a 0-10 scale) with standard error, confidence interval",
        "and design effect, optionally by groups (one to three variables, combined) with a design-based test",
        "that all group means are equal. Don't-know and no-answer codes are excluded by default, and the",
        "tool refuses to average codes that are not answers on the scale. With index_variables it averages",
        "several items per person (an index) before estimating.", WORKFLOW
      ),
      c(
        list(
          variable = ellmer::type_string("Numeric variable; with index_variables, the name given to the index.", required = FALSE),
          by = ellmer::type_string("Optional grouping variable, or several separated by commas, e.g. \"SEXE,EDAT_GR\".", required = FALSE),
          index_variables = ellmer::type_array(
            ellmer::type_string(), "Variables averaged per person into an index (at least two, on comparable scales).",
            required = FALSE
          ),
          index_reverse = ellmer::type_array(
            ellmer::type_string(), "Index variables whose scale runs the other way and is mirrored before averaging.",
            required = FALSE
          ),
          index_min_valid = ellmer::type_integer("Valid answers needed for a person to get an index (default: all).", required = FALSE)
        ),
        analysis_arguments()
      )
    ),
    tool(
      tool_compare, "ceo_compare",
      paste(
        "Test differences between groups or between waves: the percentage in some categories",
        "(statistic \"proportion\", with codes) or the mean (statistic \"mean\") in each group of `by`, and",
        "each group's difference from the reference group with its standard error, confidence interval and",
        "p-value. With a merged file and by=\"REO\" it compares waves: independent waves, or the panel's",
        "waves with the person as the cluster. Use it instead of checking whether intervals overlap.", WORKFLOW
      ),
      c(
        list(
          variable = ellmer::type_string("Variable compared."),
          by = ellmer::type_string("Grouping variable, e.g. \"SEXE\", or \"REO\" to compare waves of a merged file."),
          statistic = ellmer::type_enum(c("proportion", "mean"), "Compare the percentage in `codes` (default) or the mean.", required = FALSE),
          codes = ellmer::type_string("For proportions: the category codes counted, e.g. \"1\" or \"1,2\".", required = FALSE),
          groups = ellmer::type_string("Only these codes of `by`, e.g. \"1093,1151\".", required = FALSE),
          reference = ellmer::type_string("Code of the reference group (default the first).", required = FALSE)
        ),
        analysis_arguments()
      )
    ),
    tool(
      tool_panel_change, "ceo_panel_change",
      paste(
        "Change within the same people between two waves of a panel merged file (e.g. \"longitudinal\"):",
        "the mean change, or the change in the percentage of each category and the transitions between",
        "categories, with paired standard errors. Only respondents interviewed in both waves are compared.",
        "Uses the panel weight if the file has one, otherwise the later wave's weight (stated in method).", WORKFLOW
      ),
      list(
        reo = ellmer::type_string("Merged panel dataset id, e.g. \"longitudinal\"."),
        variable = ellmer::type_string("Variable name."),
        wave_from = ellmer::type_string("Earlier wave (REO number), e.g. \"1093\"."),
        wave_to = ellmer::type_string("Later wave (REO number), e.g. \"1151\"."),
        statistic = ellmer::type_enum(
          c("auto", "mean", "categories"),
          "\"auto\" (default) gives the mean for scales with more than seven answers, categories otherwise.",
          required = FALSE
        ),
        weight = analysis_arguments()$weight,
        filters = ellmer::type_string("Keep only respondents with these codes in the later wave, e.g. \"SEXE=2\".", required = FALSE),
        drop_dk_na = ellmer::type_boolean("Exclude don't-know / no-answer codes (default true for means, false for categories).", required = FALSE),
        exclude_codes = analysis_arguments()$exclude_codes,
        keep_declared_missing = analysis_arguments()$keep_declared_missing,
        conf_level = analysis_arguments()$conf_level
      )
    ),
    tool(
      tool_trend, "ceo_trend",
      paste(
        "Distribution of one variable in each wave of a merged dataset (e.g. \"bop_presencial\"): for every",
        "wave its REO number, year, month, base, design, and the percentage and confidence interval of each",
        "category. Waves where the question was not asked are listed separately. The merged files are",
        "harmonised by the CEO, but check the questionnaires for wording or mode changes before reading the",
        "series as a trend. To test a change between waves use ceo_compare (by=\"REO\") or, in the panel,",
        "ceo_panel_change.", WORKFLOW
      ),
      c(
        list(
          variable = ellmer::type_string("Variable name."),
          wave = ellmer::type_string("Variable identifying waves; default REO.", required = FALSE)
        ),
        analysis_arguments()
      )
    ),
    tool(tool_loaded_datasets, "ceo_loaded_datasets", "Microdata files currently loaded in memory, and the cache directory.")
  )
}
