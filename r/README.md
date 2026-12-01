# ceostats

The R companion to the [ceo-mcp](../README.md) Python server. It runs a second MCP server, `ceo-stats`, with design-based estimates on the microdata of the CEO's Registre d'Estudis d'Opinió and on the CEO's merged microdata files, using `haven` to read the files and `survey` for variance estimation.

The Python server remains the entry point for searching the register, reading documents and looking up variables. This server only does the statistics, and it reads and writes the same download cache, so a file downloaded by either server is reused by the other. It can also run on its own: it looks up the microdata URL in the register and downloads the file itself.

## Tools

| Tool | Returns |
|---|---|
| `ceo_svy_frequencies` | For each category: percentage, standard error, logit confidence interval, design effect, unweighted and weighted counts. |
| `ceo_svy_crosstab` | For each cell: percentage (column, row or total), standard error, confidence interval, design effect and counts; column bases; Rao-Scott F test and Cramér's V. |
| `ceo_svy_mean` | Mean, standard error, confidence interval and design effect, overall and by group; Wald test that all group means are equal. |
| `ceo_svy_trend` | For each wave of a merged dataset: year, month, base, design, and the percentage and confidence interval of each category. |

Arguments, in addition to `reo` (a REO number or a merged dataset id such as `"bop_presencial"`) and the variables:

| Argument | Meaning |
|---|---|
| `weight` | `"auto"` (default), `"none"`, or a variable name. |
| `filters` | Cases to keep, as text: `"EDAT_GR=1,2; SEXE=2"`. |
| `drop_dk_na` | Exclude "no ho sap" / "no contesta" categories (default `false`, `true` for means). |
| `exclude_codes` | Further codes to exclude, as text: `"P29=98,99"`. |
| `keep_declared_missing` | Keep values declared missing in the SPSS file. |
| `cluster`, `strata` | `"auto"` (default), `"none"`, or a variable name. See below. |
| `conf_level` | Confidence level (default 0.95). |
| `file_index` | Which microdata file to use when a study has several. |

## Sampling design

With `cluster="auto"` and `strata="auto"`, the server looks for the design variables of the face-to-face Baròmetres: the census section (`SECCIO_TEORICA`, or else `ID_RUTA`) as the primary sampling unit, and the group of politically similar sections (`CLUSTER_24`, or else `CLUSTER_21`) as the stratum. It uses them when every analysed case has one; otherwise it treats the sample as weighted simple random sampling and says so in the `method` block. In merged files each wave is an independent sample, so clusters and strata are defined within waves, and `ceo_svy_trend` estimates each wave with its own design.

For the second 2026 wave (REO 1169), using the design raises the standard error of support for independence from 1.15 to 1.20 points (design effect 1.08). Clustering alone would give a design effect of about 2; the strata absorb most of it.

## Installation

```r
install.packages("remotes")
remotes::install_github("jordi-munoz/ceo-mcp", subdir = "r")
```

From a local clone: `R CMD INSTALL r`. On Windows, R may print a message asking to install Rtools; the package is pure R and does not need it.

Run the server with `Rscript -e "ceostats::serve()"`. Client configuration for Claude, Codex, Gemini CLI, Cursor and VS Code is in the [main README](../README.md#connecting-a-client).

The functions can also be used directly from R:

```r
library(ceostats)
ds <- load_study("1169")
svy_frequencies(ds, "ACTITUD_INDEPENDENCIA", drop_dk_na = TRUE)
svy_mean(ds, "IDEOL_0_10", by = "EDAT_GR")

bop <- load_study("bop_presencial")
svy_trend(bop, "ACTITUD_INDEPENDENCIA", drop_dk_na = TRUE)
```

## Notes

* Case selection mirrors the Python server, so point estimates and bases are identical; only the inference differs.
* SPSS files are read lazily: metadata from the header, and each column the first time it is needed.
* Merged files are checked for a new version at most once a day (`CEO_MCP_MERGED_REFRESH`, in seconds), using the same version records as the Python server.
* The design effect is computed against simple random sampling of the same number of cases.
* Only `.sav`, `.zsav`, `.dta` and zip archives containing them are read. CSV files have no labels and are left to the Python server.
* `mcptools` reports a generic server name and instructions to the client. The workflow guidance is in each tool's description instead.

## Tests

```r
testthat::test_local("r")
```
