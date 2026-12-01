# ceo-mcp

An MCP (Model Context Protocol) server for the Registre d'Estudis d'Opinió (REO) of the Centre d'Estudis d'Opinió (CEO, Generalitat de Catalunya). It lets AI assistants such as Claude search the register, read study documents, and compute weighted descriptive statistics directly from the anonymised microdata.

The design follows the INE server ([es-ine/mcp](https://github.com/es-ine/mcp)): Python, `uv`, local stdio transport, read-only tools, caching, and provenance attached to every result. It differs in one respect. INE serves pre-aggregated tables, whereas the REO publishes metadata, PDF documents and microdata files, so this server downloads and parses the microdata and computes the estimates itself.

## Data sources

* Register metadata: the open data dataset [Registre d'Estudis d'Opinió (REO) del Centre d'Estudis d'Opinió](https://analisi.transparenciacatalunya.cat/Sector-P-blic/Registre-d-Estudis-d-Opini-REO-del-Centre-d-Estudi/m5mb-xt5e), queried through the Socrata SODA API (`m5mb-xt5e`).
* Documents and microdata: the files linked from each record, hosted at `documents.dadesobertes.gencat.cat`.

No authentication is required. A Socrata application token can be set to raise rate limits (see Configuration). Data are published by the CEO under the portal's terms of use and should be cited accordingly.

## Tools

All tools are read-only.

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
| `ceo_loaded_datasets` | Files currently loaded in memory. |

The recommended sequence is search, read the questionnaire, list and describe variables, and then analyse. Invalid identifiers return an error beginning with `BLOCKED` that names the tool which resolves the problem.

## Installation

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

### Claude Code

```bash
claude mcp add ceo -- uv run --directory /path/to/ceo-mcp ceo-mcp
```

### Claude Desktop

Add to `claude_desktop_config.json` (Settings, Developer, Edit Config):

```json
{
  "mcpServers": {
    "ceo": {
      "command": "uv",
      "args": ["run", "--directory", "/path/to/ceo-mcp", "ceo-mcp"]
    }
  }
}
```

On macOS, if Claude Desktop cannot find `uv`, give its full path (the output of `which uv`).

### Streamable HTTP

```bash
uv run ceo-mcp --http --host 127.0.0.1 --port 8000
```

## Configuration

Environment variables, all optional:

| Variable | Default | Meaning |
|---|---|---|
| `CEO_MCP_CACHE_DIR` | `~/.cache/ceo-mcp` | Where downloaded files and extracted text are stored. |
| `CEO_MCP_MAX_DATASETS` | `4` | Number of microdata files kept in memory. |
| `CEO_MCP_MAX_DOWNLOAD_MB` | `500` | Maximum size of a single download. |
| `CEO_MCP_REGISTRY_TTL` | `3600` | Seconds register queries are cached in memory. |
| `CEO_MCP_HTTP_TIMEOUT` | `60` | Timeout for register queries, in seconds. |
| `CEO_MCP_DOWNLOAD_TIMEOUT` | `300` | Timeout for file downloads, in seconds. |
| `SOCRATA_APP_TOKEN` | none | Socrata application token. |

Downloaded files are cached permanently, since published documents do not change. Delete the cache directory to force a refresh.

## Methodological notes

Every analytical result includes a `method` block with the REO number, the file used, the weight, the filters, every exclusion with its count, and the unweighted and weighted bases. Figures reported from the server should carry this information.

* Weights. With `weight="auto"` the server looks for a weight variable by name (`PONDERA`, `PES`, `PESO`, `WEIGHT`, ...) and then by label. If none is found, estimates are unweighted and the `method` block says so. The weight can be set explicitly or disabled with `weight="none"`.
* Missing values. Values declared missing in the SPSS file are excluded by default. Categories labelled as "no ho sap", "no contesta", "NS/NC" and similar are kept in frequencies and crosstabs, as in the CEO's published tables, unless `drop_dk_na=true`. They are dropped by default in `ceo_summarize`, where they would otherwise distort means. Further codes can be excluded with `exclude_codes`.
* Inference. Estimates are descriptive. The chi-square test rescales weights to the unweighted sample size, and the standard error in `ceo_summarize` uses the Kish effective sample size. Neither accounts for stratification or clustering, because the register does not publish design variables for most studies.
* Comparability. Variable names, codes and question wording change across waves. Use `ceo_list_variables` on several REO numbers and check the questionnaires before comparing estimates over time.
* Coverage. Many older studies, and most studies in the collection "Resta d'estudis de la Generalitat", have documents but no microdata. Some microdata are only published as CSV or Excel files; CSV files carry no labels, and Excel files are not supported.

## Development

```bash
uv run pytest
```

The tests run offline. They use real register records and a synthetic SPSS file and PDF served through a mocked HTTP layer, and they compare weighted estimates against independent calculations.

Code layout, following the INE server:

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
```

## Licence

Released under the [European Union Public Licence v1.2](LICENSE) (EUPL-1.2).
