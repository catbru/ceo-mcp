# Offline fixtures: real register records, a synthetic SPSS file and a PDF,
# served through fake versions of the three network functions.

DOCS <- "https://documents.dadesobertes.gencat.cat/ceo/docs/"

records <- function() jsonlite::fromJSON(test_path("records.json"), simplifyVector = FALSE)

make_sav <- function(path) {
  set.seed(1)
  n <- 400
  data <- data.frame(
    P29 = haven::labelled_spss(
      sample(c(1, 2, 98, 99), n, replace = TRUE, prob = c(0.4, 0.45, 0.1, 0.05)),
      labels = c("Sí" = 1, "No" = 2, "No ho sap" = 98, "No contesta" = 99),
      label = "Vol que Catalunya esdevingui un Estat independent?"
    ),
    ESQ_DRET = haven::labelled_spss(
      sample(c(0:10, 98, 99), n, replace = TRUE),
      labels = c("Extrema esquerra" = 0, "Extrema dreta" = 10, "No ho sap" = 98, "No contesta" = 99),
      na_values = 99, label = "Autoubicació ideològica (0 extrema esquerra, 10 extrema dreta)"
    ),
    SEXE = haven::labelled_spss(sample(c(1, 2), n, replace = TRUE), labels = c("Home" = 1, "Dona" = 2)),
    PONDERA = round(runif(n, 0.5, 1.5), 4)
  )
  haven::write_sav(data, path)
  data
}

make_pdf <- function(path, pages) {
  grDevices::pdf(path)
  for (text in pages) {
    graphics::plot.new()
    graphics::text(0.5, 0.5, text)
  }
  grDevices::dev.off()
}

# Fake network: the register answers from records.json, files come from a
# local directory, and merged files report a version that tests can change.
local_fake_network <- function(env = parent.frame()) {
  withr::local_envvar(CEO_MCP_CACHE_DIR = withr::local_tempdir(.local_envir = env), .local_envir = env)
  served <- withr::local_tempdir(.local_envir = env)
  make_sav(file.path(served, "REO9999_microdades_anonimitzades.sav"))
  make_pdf(file.path(served, "REO9999_questionari.pdf"), c(
    "Barometre d'Opinio Politica. Questionari.",
    "P29. Vol que Catalunya esdevingui un Estat independent?",
    "ESQ_DRET. On s'ubicaria en una escala de 0 a 10?"
  ))
  state <- new.env()
  state$version <- "Wed, 10 Dec 2025 10:00:00 GMT"
  state$downloads <- 0
  state$queries <- list()
  rec <- records()
  # Caches from other tests must not leak in.
  .datasets <- get(".datasets", envir = asNamespace("ceomcp"))
  .register <- get(".register", envir = asNamespace("ceomcp"))
  .datasets$items <- list()
  .register$queries <- list()

  local_mocked_bindings(
    http_get_json = function(url, query = list()) {
      state$queries[[length(state$queries) + 1]] <- query
      if (startsWith(query$`$select` %||% "", "count(")) {
        return(list(list(n = as.character(length(rec)))))
      }
      m <- regmatches(query$`$where` %||% "", regexec("^reo = '(\\d+)'$", query$`$where` %||% ""))[[1]]
      if (length(m)) {
        return(Filter(function(r) r$reo == m[2], rec))
      }
      rows <- rec
      if (grepl("microdades_1 IS NOT NULL", query$`$where` %||% "", fixed = TRUE)) rows <- Filter(function(r) !is.null(r$microdades_1), rows)
      utils::head(rows, as.integer(query$`$limit` %||% 1000))
    },
    http_head = function(url) list(last_modified = state$version, content_length = "1"),
    http_download = function(url, path) {
      source <- file.path(served, basename(url))
      if (!file.exists(source)) stop("Download failed with HTTP 404: ", url, call. = FALSE)
      state$downloads <- state$downloads + 1
      file.copy(source, path, overwrite = TRUE)
      list(last_modified = state$version, content_length = "1")
    },
    .env = env
  )
  state$served <- served
  state
}
