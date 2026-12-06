# ceo-mcp

[Català](README.md) · **English**

An MCP (Model Context Protocol) server for the Registre d'Estudis d'Opinió (REO) of the Centre d'Estudis d'Opinió (CEO, Generalitat de Catalunya), written in R. It lets AI assistants search the register, read study documents, and compute design-based estimates (proportions, crosstabs, means and trends across waves) from the anonymised microdata of single studies and of the CEO's merged files. Any MCP client works: Claude Code, Claude Desktop, OpenAI Codex, Gemini CLI, Cursor, VS Code with GitHub Copilot, and others.

The package is `ceomcp`. It reads the files with `haven` and estimates variances with `survey`, using the sampling design variables automatically when a file has them. Every result carries provenance: the study, the weight, the filters, every exclusion, the bases and the design.

A detailed user guide in Catalan, with worked examples, is in [docs/guia-usuari.md](docs/guia-usuari.md).

## Data sources

* Register metadata: the open data dataset [Registre d'Estudis d'Opinió (REO) del Centre d'Estudis d'Opinió](https://analisi.transparenciacatalunya.cat/Sector-P-blic/Registre-d-Estudis-d-Opini-REO-del-Centre-d-Estudi/m5mb-xt5e), queried through the Socrata SODA API (`m5mb-xt5e`).
* Documents and microdata: the files linked from each record, hosted at `documents.dadesobertes.gencat.cat`.
* Merged microdata ("microdades acumulades"): the files listed on the CEO's [microdata page](https://web.gencat.cat/ca/generalitat/dades-indicadors/centre-estudis-opinio/microdades), on the same host. They are not in the register.

No authentication is required. A Socrata application token can be set to raise rate limits (see Configuration). Data are published by the CEO under the portal's terms of use and should be cited accordingly.

## Tools

All tools are read-only.

| Tool | Purpose |
|---|---|
| `ceo_search_studies` | Search the register by text, collection (Baròmetres, Òmnibus, ...), thematic descriptor, fieldwork years, methodology, promoter, and availability of microdata. Searches a local copy of the register ignoring accents and word forms, with Catalan, Spanish and English synonyms. Also searches the question labels of studies that publish SPSS microdata and shows the matching questions (`matched_questions`). The assistant can add reformulations of the query (`alternative_queries`), which are searched and fused with it. Explains empty results. |
| `ceo_search_questions` | Search SPSS variable names and labels across a local catalogue of studies. Returns the REO, variable and source file. Labels can differ from the wording in the questionnaire. |
| `ceo_get_study` | Full record for one or more REO numbers: fieldwork, universe, sample, sampling error, links to all documents and microdata files, and the merged files that also hold the study. |
| `ceo_read_document` | Text of a questionnaire, technical sheet, report (PDF) or statistical tables (.xls, .xlsx, .csv), page by page, or snippets around a search term. |
| `ceo_list_merged_datasets` | The merged microdata files, from the CEO's open-data catalogue (`gp4k-sxxn`): waves, dates, mode of administration, universe and status. |
| `ceo_list_variables` | List or search variables by name and label, in one or more studies or merged datasets, or in every downloaded merged file at once (`["all_merged"]`). Also reports the weight, other weights, design variables and the panel identifier. |
| `ceo_describe_variables` | Variable labels, value labels, declared missing values, the type of "Valor perdut per ..." codes, ranges, the raw or recoded (`_R`) version, and a direct vote-intention notice. |
| `ceo_frequencies` | Weighted percentages with standard errors, logit confidence intervals and design effects. |
| `ceo_crosstab` | Weighted crosstab with column, row or total percentages, a standard error and confidence interval for every cell, and the Rao-Scott test. |
| `ceo_summarize` | Weighted mean with standard error, confidence interval and design effect, optionally by group (one to three variables combined) with a Wald test of equal means. Also builds per-person indices (the mean of several items). |
| `ceo_compare` | Differences in a percentage or a mean between groups or waves, with standard error, interval and p-value. |
| `ceo_panel_change` | Change within the same people between two waves of the longitudinal panel: the mean change, or changes in percentages and transitions between categories. |
| `ceo_trend` | Percentages with confidence intervals in each wave of a merged dataset, each wave estimated with its own design. |
| `ceo_loaded_datasets` | Files currently loaded in memory. |

The recommended sequence is search, read the questionnaire, list and describe variables, and then analyse. Invalid identifiers return an error beginning with `BLOCKED` that names the tool which resolves the problem and, for variable names, suggests similar names.

The analysis tools share these arguments:

| Argument | Meaning |
|---|---|
| `reo` | A REO number, or a merged dataset id such as `"bop_presencial"`. |
| `weight` | `"auto"` (default), `"none"`, or a variable name. |
| `filters` | Cases to keep, as text: `"EDAT_GR=1,2; SEXE=2"`. |
| `drop_dk_na` | Exclude "no ho sap" / "no contesta" categories (default `false`, `true` for means). |
| `exclude_codes` | Further codes to exclude, as text: `"P29=98,99"`. |
| `keep_declared_missing` | Keep values declared missing in the SPSS file. |
| `cluster`, `strata` | `"auto"` (default), `"none"`, or a variable name. See Methodological notes. |
| `conf_level` | Confidence level (default 0.95). |
| `file_index` | Which microdata file to use when a study has several. |

### Question catalogue

`ceo_search_questions` uses a catalogue of the SPSS variable labels of every single study that publishes microdata. A [workflow](.github/workflows/questions-catalogue.yml) rebuilds it every week and publishes it in the [`questions-catalogue` release](https://github.com/jordi-munoz/ceo-mcp/releases/tag/questions-catalogue) (about 1.2 MB). The server downloads it on the first search and checks its SHA-256 checksum; nothing needs to be done.

To add studies published after the latest catalogue, or not to depend on GitHub (`CEO_MCP_QUESTIONS_URL=none`), build a local catalogue with the same cache directory as the server:

```bash
Rscript -e 'ceomcp::update_questions(c("1170"))'
```

Without REO numbers, `update_questions()` downloads the SPSS files of every study (about 1 GB). Local entries are added to the published catalogue and take precedence.

### Merged datasets

| Id | File |
|---|---|
| `bop_presencial` | Baròmetre d'Opinió Política, face-to-face waves since 2014 (34 waves, 61,838 interviews, 1,560 variables; about 250 MB) |
| `bop_telefonica` | Baròmetre d'Opinió Política, telephone waves 2006-2013 |
| `context` | Context surveys |
| `vdg_telefonica`, `vdg_presencial`, `vdg_autoadministrada` | Valoració del Govern, by survey mode |
| `debats` | Debats |
| `longitudinal` | Longitudinal survey |

The id replaces the REO number in every microdata tool. Each record keeps the REO number of its wave in the variable `REO`, so waves can be filtered (`"REO=1169"`) or compared with `ceo_trend`. Files are read lazily: variable names and labels come from the file header, and only the columns an analysis needs are read (a couple of seconds for the largest file). The CEO updates merged files as waves are added, so the server checks once a day whether a newer version is published and downloads it if so.

## Installation

Requirements: R 4.1 or later.

```r
install.packages("remotes")
remotes::install_github("jordi-munoz/ceo-mcp")
```

On Windows, R may print a message asking to install Rtools; the package is pure R and does not need it.

Check access to the live register and load one study (by default REO 1169, the second 2026 wave of the Baròmetre d'Opinió Política), or download a merged file in advance:

```bash
Rscript -e "ceomcp::check()"
Rscript -e "ceomcp::check('bop_presencial')"
```

Download the largest merged file in advance: 250 MB may take longer than a client's tool timeout.

## Connecting a client

Every client needs the same command: `Rscript` with the arguments `-e ceomcp::serve()`. If the client cannot find `Rscript`, give its full path; on Windows it is usually `C:\Program Files\R\R-x.y.z\bin\Rscript.exe`.

The first analysis of a study downloads its microdata, and a trend across many waves can take around 15 seconds. Raise the client's tool timeout where it allows it.

### Claude Code

```bash
claude mcp add ceo -- Rscript -e "ceomcp::serve()"
```

### Claude Desktop

Settings, Developer, Edit Config (`claude_desktop_config.json`):

```json
{
  "mcpServers": {
    "ceo": {
      "command": "Rscript",
      "args": ["-e", "ceomcp::serve()"]
    }
  }
}
```

### OpenAI Codex (CLI and IDE extension)

```bash
codex mcp add ceo -- Rscript -e "ceomcp::serve()"
```

or in `~/.codex/config.toml`:

```toml
[mcp_servers.ceo]
command = "Rscript"
args = ["-e", "ceomcp::serve()"]
startup_timeout_sec = 60
tool_timeout_sec = 300
```

### Gemini CLI

`~/.gemini/settings.json` (timeout in milliseconds):

```json
{
  "mcpServers": {
    "ceo": {
      "command": "Rscript",
      "args": ["-e", "ceomcp::serve()"],
      "timeout": 300000
    }
  }
}
```

### Cursor

`~/.cursor/mcp.json` (all projects) or `.cursor/mcp.json` (one project), with the same `mcpServers` block as Claude Desktop.

### VS Code (GitHub Copilot agent mode)

`.vscode/mcp.json` in the workspace, or the user configuration opened with *MCP: Open User Configuration*:

```json
{
  "servers": {
    "ceo": {
      "type": "stdio",
      "command": "Rscript",
      "args": ["-e", "ceomcp::serve()"]
    }
  }
}
```

### Streamable HTTP

For clients that connect to a URL rather than launching a process:

```bash
Rscript -e "ceomcp::serve('http', port = 8000)"
```

## Using the functions from R

The estimators can be called directly, without an assistant:

```r
library(ceomcp)
ds <- load_study("1169")
svy_frequencies(ds, "ACTITUD_INDEPENDENCIA", drop_dk_na = TRUE)
svy_crosstab(ds, "ACTITUD_INDEPENDENCIA", "EDAT_GR")
svy_mean(ds, "IDEOL_0_10", by = "EDAT_GR")

bop <- load_study("bop_presencial")
svy_trend(bop, "ACTITUD_INDEPENDENCIA", drop_dk_na = TRUE)
```

## Configuration

Environment variables, all optional.

| Variable | Default | Meaning |
|---|---|---|
| `CEO_MCP_CACHE_DIR` | `~/.cache/ceo-mcp` | Where downloaded files and extracted text are stored. |
| `CEO_MCP_MAX_DATASETS` | `4` | Number of microdata files kept in memory. |
| `CEO_MCP_MAX_DOWNLOAD_MB` | `500` | Maximum size of a single download. |
| `CEO_MCP_REGISTRY_TTL` | `3600` | Seconds register queries are cached in memory. |
| `CEO_MCP_MERGED_REFRESH` | `86400` | Seconds between checks for a new version of a merged file. |
| `CEO_MCP_HTTP_TIMEOUT` | `60` | Timeout for register queries, in seconds. |
| `CEO_MCP_DOWNLOAD_TIMEOUT` | `300` | Timeout for file downloads, in seconds. |
| `CEO_MCP_MIN_BASE` | `50` | Unweighted base below which an estimate is flagged `low_base`. |
| `CEO_MCP_SUPPRESS_BASE` | `10` | Unweighted base below which an estimate is suppressed. |
| `SOCRATA_APP_TOKEN` | none | Socrata application token. |

Files of single studies are cached permanently, since published documents do not change; merged files are checked as described above. Delete the cache directory to force a refresh.

## Methodological notes

Every analytical result includes a `method` block with the REO number or merged dataset, the file used, the weight, the filters, every exclusion with its count, the unweighted and weighted bases, and the design. Figures reported from the server should carry this information. It also includes a ready-made source line (`source_note`, in Catalan) to print under a table or chart. The tools ask the assistant to chart the estimates and intervals they return rather than recompute them from the microdata; trends give the fieldwork dates of each wave.

* Weights. With `weight="auto"` the server looks for a weight variable by name (`PONDERA`, `WEIGHT`, ...) and then by label. Ambiguous names (`PES`, `PESO`, `FACTOR`) count only when the label speaks of weighting. The `method` block says how the weight was chosen and lists alternatives. If none is found, estimates are unweighted and the `method` block says so. A detected weight may be constant: in the 2026 Baròmetres, `PONDERA` is 1 for every case.
* Missing values. Values declared missing in the SPSS file are excluded by default. Categories labelled as "no ho sap", "no contesta", "NS/NC" and similar are kept in frequencies and crosstabs, as in the CEO's published tables, unless `drop_dk_na=true`. They are dropped by default for means. Further codes can be excluded with `exclude_codes`.
* "Valor perdut per ..." codes. Self-administered studies and the panel use codes such as 2222, 7777 or 8888 with this label, without declaring them missing in the SPSS file. The server recognises them by their label (not their number, since the same numbers are valid codes in other variables): structural codes (question not asked, filter, mode, technical error, information not recoverable) are always excluded, and non-response codes (omitted answer, unclassifiable answer, prefer not to answer) are treated as "no contesta". Means refuse to run while codes that are not answers on the scale remain, and say which ones to exclude.
* Small bases. Estimates on fewer than 50 cases are flagged `low_base`, and those on fewer than 10 are suppressed. Every estimate also carries the effective n (the base divided by the design effect).
* Vote intention. Direct vote-intention variables carry a notice: they are not the CEO's estimate, which is published in the results report.
* Sampling design. The face-to-face Baròmetres sample census sections within strata of politically similar sections. Their files carry the section (`SECCIO_TEORICA`, from 2019) and the stratum (`CLUSTER_21` from 2022, `CLUSTER_24` from mid-2025). With the default `cluster="auto"` and `strata="auto"`, the server uses these variables whenever every analysed case has them; in merged files, clusters and strata are defined within each wave. When they are missing, as in earlier waves and most other studies, the sample is treated as weighted simple random sampling and standard errors are likely to be too small: in the 2019-2020 waves, which have sections but no strata, design effects are around 2.
* Inference. Variances are estimated by Taylor linearisation; percentages get logit intervals; crosstabs use the Rao-Scott second-order correction; differences in means use a design-based Wald test. Design effects are relative to simple random sampling of the same number of cases.
* Comparability. The merged files are harmonised by the CEO: the same names and codes in every wave. Use them for any question about more than one wave. Between single-study files, names, codes and wording change; check the questionnaires. To compare waves or groups, use `ceo_compare` rather than checking whether intervals overlap.
* Panel. The longitudinal file is a panel: `ID_ANONIM` identifies the same person across waves. When an analysis pools waves, the person is the cluster. `ceo_panel_change` compares the same people between two waves; since the file has no panel weight, it uses the later wave's weight, which does not correct for panel attrition.
* Coverage. Many older studies, and most studies in the collection "Resta d'estudis de la Generalitat", have documents but no microdata. Some microdata are only published as CSV or Excel files; CSV files carry no labels, and Excel files are not supported.

## Limitations of the MCP layer

The server uses [mcptools](https://posit-dev.github.io/mcptools/). It handles one request at a time, so a long download or trend delays other calls until it finishes. It also reports a generic server name and instructions to the client; the recommended workflow is therefore written into the descriptions of the tools.

## Development

```r
testthat::test_local()
```

The tests run offline. They use real register records and a synthetic SPSS file and PDF served through fake network functions, and they compare weighted estimates against independent calculations.

Code layout:

```
R/
  config.R      endpoints, catalogues and settings
  http.R        network access (register queries, downloads, version checks)
  register.R    register search and records, cache and downloads
  documents.R   PDF text extraction and search
  microdata.R   reading SPSS, Stata and CSV files lazily; metadata; weight detection
  stats.R       design-based estimates with survey
  tools.R       MCP tool definitions
  server.R      serve() and check()
docs/
  guia-usuari.md user guide (Catalan)
```

Version 0.1 was a Python server with an optional R companion for the statistics. It is in the repository history.

## Licence

Released under the [European Union Public Licence v1.2](LICENSE) (EUPL-1.2).
