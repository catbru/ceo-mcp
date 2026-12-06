# Build the question catalogue and export it for the questions-catalogue release.
#
# Usage: Rscript .github/scripts/build-questions.R <output-dir> [REO ...]
#
# Without REOs it indexes every study in the register that publishes an SPSS
# file, revalidating cached files against the server, and refuses to export a
# catalogue that looks broken. It writes questions.json.gz, its .sha256 file
# and release-notes.md to the output directory.

args <- commandArgs(trailingOnly = TRUE)
out_dir <- if (length(args)) args[[1]] else "catalogue"
reos <- if (length(args) > 1) args[-1] else NULL

res <- ceomcp::update_questions(reos, refresh = is.null(reos))
indexed <- vapply(res$studies, function(s) s$status %in% c("updated", "unchanged"), logical(1))
cat(sprintf(
  "Studies with SPSS files: %d indexed (%d updated, %d unchanged), %d errors; %d without SPSS files.\n",
  sum(indexed), res$updated, res$unchanged, res$errors, res$no_spss
))
for (s in res$studies) {
  if (identical(s$status, "error")) cat(sprintf("  REO %s: %s\n", s$reo, s$error))
}

# Guard against publishing a partial catalogue after a network or parsing failure.
if (res$errors > 0.1 * (sum(indexed) + res$errors)) {
  stop("More than 10% of the studies with SPSS files could not be indexed; not exporting.", call. = FALSE)
}
if (is.null(reos) && sum(indexed) < 100) {
  stop("Fewer than 100 studies indexed; not exporting.", call. = FALSE)
}

indexed_reos <- vapply(res$studies[indexed], `[[`, character(1), "reo")
info <- ceomcp:::export_questions(file.path(out_dir, "questions.json.gz"), reos = indexed_reos)
cat(sprintf("Exported %d studies and %d labels to %s\n", info$studies, info$labels, info$path))

failed <- vapply(Filter(function(s) identical(s$status, "error"), res$studies), `[[`, character(1), "reo")
writeLines(c(
  "Catàleg de preguntes per a `ceo_search_questions`: les etiquetes de variable dels fitxers SPSS dels",
  "estudis individuals del Registre d'Estudis d'Opinió (REO) del Centre d'Estudis d'Opinió.",
  "",
  sprintf("* Generat: %s UTC", format(Sys.time(), "%Y-%m-%d %H:%M", tz = "UTC")),
  sprintf("* Estudis: %d", info$studies),
  sprintf("* Etiquetes: %d", info$labels),
  if (length(failed)) sprintf("* Estudis que no s'han pogut indexar: %s", paste(failed, collapse = ", ")),
  "",
  "Font: microdades publicades pel CEO (Generalitat de Catalunya). Les etiquetes no són la redacció",
  "literal dels qüestionaris. Fitxer generat automàticament cada setmana pel workflow `questions-catalogue`."
), file.path(out_dir, "release-notes.md"))
