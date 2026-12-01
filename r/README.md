# ceostats

The R companion to the [ceo-mcp](../README.md) Python server. It runs a second MCP server, `ceo-stats`, with design-based estimates on the microdata of the CEO's Registre d'Estudis d'Opinió, using `haven` to read the files and `survey` for variance estimation.

The Python server remains the entry point for searching the register, reading documents and looking up variables. This server only does the statistics, and it reads and writes the same download cache, so a file downloaded by either server is reused by the other. It can also run on its own: it looks up the microdata URL in the register and downloads the file itself.

## Tools

| Tool | Returns |
|---|---|
| `ceo_svy_frequencies` | For each category: percentage, standard error, logit confidence interval, design effect, unweighted and weighted counts. |
| `ceo_svy_crosstab` | For each cell: percentage (column, row or total), standard error, confidence interval, design effect and counts; column bases; Rao-Scott F test and Cramér's V. |
| `ceo_svy_mean` | Mean, standard error, confidence interval and design effect, overall and by group; Wald test that all group means are equal. |

Arguments, in addition to `reo` and the variables:

| Argument | Meaning |
|---|---|
| `weight` | `"auto"` (default), `"none"`, or a variable name. |
| `filters` | Cases to keep, as text: `"EDAT_GR=1,2; SEXE=2"`. |
| `drop_dk_na` | Exclude "no ho sap" / "no contesta" categories (default `false`, `true` for means). |
| `exclude_codes` | Further codes to exclude, as text: `"P29=98,99"`. |
| `keep_declared_missing` | Keep values declared missing in the SPSS file. |
| `cluster`, `strata` | Design variables, if the file has them. Without them the sample is treated as weighted simple random sampling. |
| `conf_level` | Confidence level (default 0.95). |
| `file_index` | Which microdata file to use when a study has several. |

## Installation

```r
install.packages("remotes")
remotes::install_github("jordi-munoz/ceo-mcp", subdir = "r")
```

From a local clone: `R CMD INSTALL r`.

Run the server with `Rscript -e "ceostats::serve()"`. Client configuration for Claude, Codex, Gemini CLI, Cursor and VS Code is in the [main README](../README.md#connecting-a-client).

The functions can also be used directly from R:

```r
library(ceostats)
ds <- load_study("1169")
svy_frequencies(ds, "ACTITUD_INDEPENDENCIA", drop_dk_na = TRUE)
svy_mean(ds, "IDEOL_0_10", by = "EDAT_GR")
```

## Notes

* Case selection mirrors the Python server, so point estimates and bases are identical; only the inference differs.
* The design effect is computed against simple random sampling of the same number of cases.
* Only `.sav`, `.zsav`, `.dta` and zip archives containing them are read. CSV files have no labels and are left to the Python server.
* `mcptools` reports a generic server name and instructions to the client. The workflow guidance is in each tool's description instead.

## Tests

```r
testthat::test_local("r")
```
