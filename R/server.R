# Entry points.

#' Run the MCP server over stdio (default) or HTTP.
#'
#' Clients launch it with `Rscript -e "ceomcp::serve()"`.
serve <- function(type = c("stdio", "http"), ...) {
  mcptools::mcp_server(tools = ceo_tools(), type = match.arg(type), session_tools = FALSE, ...)
}

#' Check access to the register and load one study or merged dataset.
#'
#' Use it to verify an installation, or to download a large merged file
#' before using it from a client: `Rscript -e "ceomcp::check('bop_presencial')"`.
check <- function(reo = "1169") {
  cat("Cache directory:", cache_dir(), "\n")
  count <- register_query(list(`$select` = "count(reo) AS n"))
  cat("Register reachable:", count[[1]]$n, "studies.\n")
  mid <- merged_id(reo)
  if (!is.null(mid)) {
    cat("Merged dataset", mid, ": downloading or checking for a new version...\n")
  } else {
    study <- get_study(reo)
    cat(sprintf("REO %s: %s\n", study$reo, study$title))
    cat("  documents:", if (length(study$documents)) paste(names(study$documents), collapse = ", ") else "none", "\n")
    cat("  microdata:", if (study$has_microdata) paste(vapply(study$microdata, `[[`, "", "format"), collapse = ", ") else "none", "\n")
    if (!study$has_microdata) {
      return(invisible(study))
    }
  }
  ds <- load_study(reo)
  cat(sprintf("  loaded %s: %d rows, %d variables\n", ds$url, ds$n_rows, length(ds$variables)))
  cat("  detected weight:", detect_weight(ds) %||% "none", "\n")
  design <- design_variables(ds)
  if (length(design)) {
    cat("  design variables:", paste(names(design), vapply(design, paste, "", collapse = "/"), sep = " = ", collapse = "; "), "\n")
  }
  if (isTRUE(ds$merged) && "REO" %in% ds$variables) {
    waves <- sort(unique(codes_of(ds_col(ds, "REO"))))
    cat(sprintf("  waves: %d (REO %s to %s)\n", length(waves), waves[1], waves[length(waves)]))
  }
  invisible(ds)
}
