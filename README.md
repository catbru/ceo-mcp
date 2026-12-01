# ceo-mcp

MCP (Model Context Protocol) servers for the Registre d'Estudis d'Opinió (REO) of the Centre d'Estudis d'Opinió (CEO, Generalitat de Catalunya). They let AI assistants search the register, read study documents, and compute weighted estimates directly from the anonymised microdata. Any MCP client works: Claude Code, Claude Desktop, OpenAI Codex, Gemini CLI, Cursor, VS Code with GitHub Copilot, and others.

The repository contains two servers:

* **`ceo`** (Python, required): the register, documents, variable metadata, descriptive statistics and trends across waves.
* **`ceo-stats`** (R, optional, in [`r/`](r/)): design-based estimates with the `survey` package, adding standard errors, confidence intervals, design effects and design-based tests. It uses the sampling design variables automatically when a file has them, and shares the Python server's download cache.

Both servers work with single studies from the register and with the CEO's merged microdata files, which hold every wave of a series in one file.

The design follows the INE server ([es-ine/mcp](https://github.com/es-ine/mcp)): local stdio transport, read-only tools, caching, and provenance attached to every result. It differs in one respect. INE serves pre-aggregated tables, whereas the REO publishes metadata, PDF documents and microdata files, so these servers download and parse the microdata and compute the estimates themselves.

A detailed user guide in Catalan, with worked examples, is in [docs/guia-usuari.md](docs/guia-usuari.md).

## Data sources

* Register metadata: the open data dataset [Registre d'Estudis d'Opinió (REO) del Centre d'Estudis d'Opinió](https://analisi.transparenciacatalunya.cat/Sector-P-blic/Registre-d-Estudis-d-Opini-REO-del-Centre-d-Estudi/m5mb-xt5e), queried through the Socrata SODA API (`m5mb-xt5e`).
* Documents and microdata: the files linked from each record, hosted at `documents.dadesobertes.gencat.cat`.
* Merged microdata ("microdades acumulades"): the files listed on the CEO's [microdata page](https://web.gencat.cat/ca/generalitat/dades-indicadors/centre-estudis-opinio/microdades), on the same host. They are not in the register.

No authentication is required. A Socrata application token can be set to raise rate limits (see Configuration). Data are published by the CEO under the portal's terms of use and should be cited accordingly.

## Tools

All tools are read-only.

### Python server (`ceo`)

| Tool | Purpose |
|---|---|
| `ceo_search_studies` | Search the register by text, collection (Baròmetres, Òmnibus, ...), thematic descriptor, fieldwork years, methodology, promoter, and availability of microdata. |
| `ceo_get_study` | Full record for one or more REO numbers: fieldwork, universe, sample, sampling error, and links to all documents and microdata files. |
| `ceo_read_document` | Text of a questionnaire, technical sheet or report (PDF), page by page, or snippets around a search term. |
| `ceo_list_variables` | List or search variables in the microdata of one or more studies, by name and label. Useful to locate the same item across waves. |
| `ceo_describe_variables` | Variable labels, value labels, declared missing values and ranges. |
| `ceo_frequencies` | Weighted frequency distribution. |
| `ceo_crosstab` | Weighted crosstab with column, row or total percentages, unweighted and weighted counts, and chi-square and Cramér's V. |
| `ceo_summarize` | Weighted mean, standard deviation and approximate standard error, optionally by group. |
| `ceo_trend` | Weighted distribution of a variable in each wave of a merged dataset, with the wave's REO number, year, month and base. |
| `ceo_list_merged_datasets` | The merged microdata files and their identifiers. |
| `ceo_loaded_datasets` | Files currently loaded in memory. |

### R server (`ceo-stats`)

| Tool | Purpose |
|---|---|
| `ceo_svy_frequencies` | Weighted proportions with standard errors, logit confidence intervals and design effects. |
| `ceo_svy_crosstab` | Weighted crosstab with a standard error and confidence interval for every cell, and the Rao-Scott test of independence. |
| `ceo_svy_mean` | Weighted mean with standard error, confidence interval and design effect, optionally by group with a design-based Wald test of equal means. |
| `ceo_svy_trend` | Percentages with confidence intervals in each wave of a merged dataset, each wave estimated with its own design. |

The R tools take the same arguments as their Python counterparts, plus `cluster`, `strata` and `conf_level`. Filters and exclusions are written as text, e.g. `"EDAT_GR=1,2; SEXE=2"`. Case selection follows the same rules, so point estimates and bases agree between the two servers.

### Merged datasets

| Id | File |
|---|---|
| `bop_presencial` | Baròmetre d'Opinió Política, face-to-face waves since 2014 (34 waves, 61,838 interviews, 1,560 variables; about 250 MB) |
| `bop_telefonica` | Baròmetre d'Opinió Política, telephone waves 2006-2013 |
| `context` | Context surveys |
| `vdg_telefonica`, `vdg_presencial`, `vdg_autoadministrada` | Valoració del Govern, by survey mode |
| `debats` | Debats |
| `longitudinal` | Longitudinal survey |

The id replaces the REO number in every microdata tool of both servers. Each record keeps the REO number of its wave in the variable `REO`, so waves can be filtered (`{"REO": [1169]}`) or compared with `ceo_trend` and `ceo_svy_trend`. Files are read lazily: variable names and labels come from the file header, and only the columns an analysis needs are read (a couple of seconds for the largest file). Merged files are updated by the CEO as waves are added, so both servers check once a day whether a newer version is published and download it if so. Download the largest file in advance with `uv run ceo-mcp check bop_presencial`, since 250 MB may take longer than a client's tool timeout.

The recommended sequence is search, read the questionnaire, list and describe variables, and then analyse. Invalid identifiers return an error beginning with `BLOCKED` that names the tool which resolves the problem and, for variable names, suggests similar names.

## Installation

### Python server

Requirements: Python 3.11 or later and [uv](https://docs.astral.sh/uv/).

```bash
git clone https://github.com/jordi-munoz/ceo-mcp.git
cd ceo-mcp
uv sync
```

Check access to the live register and load one study (by default REO 1169, the second 2026 wave of the Baròmetre d'Opinió Política):

```bash
uv run ceo-mcp check
uv run ceo-mcp check 1167
```

### R server (optional)

Requirements: R 4.1 or later.

```r
install.packages("remotes")
remotes::install_github("jordi-munoz/ceo-mcp", subdir = "r")
```

or, from a local clone, `R CMD INSTALL r`. See [r/README.md](r/README.md).

## Connecting a client

Every client needs the same two things: a command and its arguments. Replace `/path/to/ceo-mcp` with the absolute path of the clone. Add the `ceo-stats` entry only if you installed the R server. If the client cannot find `uv` or `Rscript`, give the full path (`which uv` or `where uv`; on Windows `Rscript.exe` is usually in `C:\Program Files\R\R-x.y.z\bin`).

| Server | Command | Arguments |
|---|---|---|
| `ceo` | `uv` | `run --directory /path/to/ceo-mcp ceo-mcp` |
| `ceo-stats` | `Rscript` | `-e ceostats::serve()` |

The first analysis of a study downloads its microdata, which can take longer than some clients' default tool timeout. Raise the timeout where the client allows it.

### Claude Code

```bash
claude mcp add ceo -- uv run --directory /path/to/ceo-mcp ceo-mcp
claude mcp add ceo-stats -- Rscript -e "ceostats::serve()"
```

### Claude Desktop

Settings, Developer, Edit Config (`claude_desktop_config.json`):

```json
{
  "mcpServers": {
    "ceo": {
      "command": "uv",
      "args": ["run", "--directory", "/path/to/ceo-mcp", "ceo-mcp"]
    },
    "ceo-stats": {
      "command": "Rscript",
      "args": ["-e", "ceostats::serve()"]
    }
  }
}
```

### OpenAI Codex (CLI and IDE extension)

```bash
codex mcp add ceo -- uv run --directory /path/to/ceo-mcp ceo-mcp
codex mcp add ceo-stats -- Rscript -e "ceostats::serve()"
```

or in `~/.codex/config.toml`:

```toml
[mcp_servers.ceo]
command = "uv"
args = ["run", "--directory", "/path/to/ceo-mcp", "ceo-mcp"]
tool_timeout_sec = 300

[mcp_servers.ceo-stats]
command = "Rscript"
args = ["-e", "ceostats::serve()"]
startup_timeout_sec = 60
tool_timeout_sec = 300
```

### Gemini CLI

`~/.gemini/settings.json` (timeout in milliseconds):

```json
{
  "mcpServers": {
    "ceo": {
      "command": "uv",
      "args": ["run", "--directory", "/path/to/ceo-mcp", "ceo-mcp"],
      "timeout": 300000
    },
    "ceo-stats": {
      "command": "Rscript",
      "args": ["-e", "ceostats::serve()"],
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
      "command": "uv",
      "args": ["run", "--directory", "/path/to/ceo-mcp", "ceo-mcp"]
    },
    "ceo-stats": {
      "type": "stdio",
      "command": "Rscript",
      "args": ["-e", "ceostats::serve()"]
    }
  }
}
```

### Streamable HTTP

For clients that connect to a URL rather than launching a process:

```bash
uv run ceo-mcp --http --host 127.0.0.1 --port 8000
Rscript -e "ceostats::serve('http', port = 8001)"
```

## Configuration

Environment variables, all optional. Both servers read the cache settings.

| Variable | Default | Meaning |
|---|---|---|
| `CEO_MCP_CACHE_DIR` | `~/.cache/ceo-mcp` | Where downloaded files and extracted text are stored. Shared by both servers. |
| `CEO_MCP_MAX_DATASETS` | `4` | Number of microdata files kept in memory. |
| `CEO_MCP_MAX_DOWNLOAD_MB` | `500` | Maximum size of a single download (Python server). |
| `CEO_MCP_REGISTRY_TTL` | `3600` | Seconds register queries are cached in memory (Python server). |
| `CEO_MCP_MERGED_REFRESH` | `86400` | Seconds between checks for a new version of a merged file. |
| `CEO_MCP_HTTP_TIMEOUT` | `60` | Timeout for register queries, in seconds (Python server). |
| `CEO_MCP_DOWNLOAD_TIMEOUT` | `300` | Timeout for file downloads, in seconds. |
| `SOCRATA_APP_TOKEN` | none | Socrata application token (Python server). |

Files of single studies are cached permanently, since published documents do not change; merged files are checked as described above. Delete the cache directory to force a refresh.

## Methodological notes

Every analytical result includes a `method` block with the REO number, the file used, the weight, the filters, every exclusion with its count, and the unweighted and weighted bases. Figures reported from either server should carry this information.

* Weights. With `weight="auto"` the servers look for a weight variable by name (`PONDERA`, `PES`, `PESO`, `WEIGHT`, ...) and then by label. If none is found, estimates are unweighted and the `method` block says so. The weight can be set explicitly or disabled with `weight="none"`. A detected weight may be constant: in the 2026 Baròmetres, `PONDERA` is 1 for every case.
* Missing values. Values declared missing in the SPSS file are excluded by default. Categories labelled as "no ho sap", "no contesta", "NS/NC" and similar are kept in frequencies and crosstabs, as in the CEO's published tables, unless `drop_dk_na=true`. They are dropped by default for means, where they would otherwise distort the result. Further codes can be excluded with `exclude_codes`.
* Inference. The Python server is descriptive: its chi-square test rescales weights to the unweighted sample size, and the standard error in `ceo_summarize` uses the Kish effective sample size. The R server estimates variances by Taylor linearisation and uses the Rao-Scott correction for crosstabs.
* Sampling design. The face-to-face Baròmetres sample census sections within strata of politically similar sections. Their files carry the section (`SECCIO_TEORICA`, from 2019) and the stratum (`CLUSTER_21` from 2022, `CLUSTER_24` from mid-2025). With the default `cluster="auto"` and `strata="auto"`, the R tools use these variables whenever every analysed case has them; in merged files, clusters and strata are defined within each wave. The `method` block states the design used. When the variables are missing, as in earlier waves and most other studies, the sample is treated as weighted simple random sampling and standard errors are likely to be too small: in the 2019-2020 waves, which have sections but no strata, design effects are around 2. The Python server reports the design variables in `ceo_list_variables` and in the `method` block but does not use them.
* Comparability. Variable names, codes and question wording change across waves. Use `ceo_list_variables` on several REO numbers and check the questionnaires before comparing estimates over time.
* Coverage. Many older studies, and most studies in the collection "Resta d'estudis de la Generalitat", have documents but no microdata. Some microdata are only published as CSV or Excel files; CSV files carry no labels and are read only by the Python server, and Excel files are not supported.

## Development

```bash
uv run pytest
Rscript -e 'testthat::test_local("r")'
```

The tests run offline. The Python tests use real register records and a synthetic SPSS file and PDF served through a mocked HTTP layer; the R tests use a synthetic labelled dataset. Both compare weighted estimates against independent calculations.

Code layout:

```
src/ceo_mcp/
  server.py      entry point and the `check` command
  tools.py       MCP server and tool definitions
  state.py       loaded datasets, documents and identifier validation
  client.py      HTTP client for the register and documents, with disk cache
  cache.py       in-memory TTL and LRU caches
  models.py      normalised register records
  microdata.py   reading SPSS, CSV and Stata files; variable metadata; weight detection
  stats.py       weighted frequencies, crosstabs and summaries
  documents.py   PDF text extraction and search
  config.py      endpoints and settings
r/
  R/register.R   register lookup and downloads into the shared cache
  R/microdata.R  reading SPSS and Stata files with haven; metadata; weight detection
  R/stats.R      design-based estimates with survey
  R/tools.R      MCP tool definitions and serve()
docs/
  guia-usuari.md user guide (Catalan)
```

## Licence

Released under the [European Union Public Licence v1.2](LICENSE) (EUPL-1.2).
