# Offline fixtures: real register records, a synthetic SPSS file and a PDF,
# served through fake versions of the three network functions.

DOCS <- "https://documents.dadesobertes.gencat.cat/ceo/docs/"

records <- function() jsonlite::fromJSON(test_path("records.json"), simplifyVector = FALSE)

# Rows of the merged-series catalogue (gp4k-sxxn), as the API returns them.
merged_records <- function() {
  list(
    list(
      codi_serie = "BOP_presencial", titol_serie = "Microdades acumulades dels BOP presencials",
      mode_admin = "Presencial", data_inici = "2014-03-02T00:00:00.000", data_fi = "2026-10-05T00:00:00.000",
      reo = "746, 758, 9999", estat = "Serie activa", univers = "Població de 18 i més anys",
      microdades_1 = list(url = paste0(DOCS, "microdades_anonimitzades_bop_presencial.sav"))
    ),
    list(
      codi_serie = "Longitudinal", titol_serie = "Microdades acumulades de l'enquesta longitudinal",
      mode_admin = "Autoadministrada", data_inici = "2024-01-01T00:00:00.000", data_fi = "2026-06-01T00:00:00.000",
      reo = "1093, 1118", estat = "Serie activa", univers = "Població de 16 i més anys",
      microdades_1 = list(url = paste0(DOCS, "microdades_anonimitzades_longitudinal.sav"))
    )
  )
}

# "Valor perdut per ..." labels, as in the self-administered studies and the panel.
LOST <- c(
  "Valor perdut per resposta no classificable" = 1111,
  "Valor perdut per no realització de la pregunta en aquella onada" = 2222,
  "Valor perdut per omissió de la pregunta en panelistes" = 3333,
  "Valor perdut per mode d'administració de l'enquesta" = 4444,
  "Valor perdut per error tècnic" = 5555,
  "Valor perdut per omissió de resposta" = 7777,
  "Valor perdut per filtre" = 8888,
  "Valor perdut per prefereixo no contestar" = 9999
)

# A panel shaped like the longitudinal file: three waves, 160 people with
# some answering in several waves, a 0-10 scale with undeclared missing codes,
# a question not asked in the second wave, municipalities with codes above
# 1000, and no design variables.
make_panel <- function(panel_weight = FALSE) {
  set.seed(11)
  people <- 1:160
  waves <- c(1093, 1118, 1151)
  rows <- do.call(rbind, lapply(seq_along(waves), function(k) {
    ids <- people[people %% 3 != (k %% 3) | people <= 60]
    data.frame(ID_ANONIM = ids, REO = waves[k], ONADA = k)
  }))
  n <- nrow(rows)
  base <- (rows$ID_ANONIM %% 11)
  scale <- pmin(10, pmax(0, base + rows$ONADA - 2 + sample(-1:1, n, replace = TRUE)))
  scale[sample(n, 12)] <- 7777
  # Two filtered cases in every wave.
  scale[unlist(lapply(waves, function(w) which(rows$REO == w)[2:3]))] <- 8888
  asked <- ifelse(rows$REO == 1118, 2222, sample(1:2, n, replace = TRUE))
  asked[sample(which(rows$REO != 1118), 5)] <- 9999
  data <- data.frame(
    REO = haven::labelled_spss(rows$REO, labels = c("1093" = 1093, "1118" = 1118)),
    ONADA = rows$ONADA,
    ID_ANONIM = rows$ID_ANONIM,
    PONDERA = round(runif(n, 0.5, 1.5), 4),
    CAT_0_10 = haven::labelled_spss(scale,
      labels = c("Mínim catalanisme" = 0, "Màxim catalanisme" = 10, LOST[c(6, 7)]),
      label = "Catalanisme (0-10)"
    ),
    ACORD = haven::labelled_spss(asked,
      labels = c("D'acord" = 1, "En desacord" = 2, LOST[c(2, 8)]),
      label = "Està d'acord amb ...?"
    ),
    MUNICIPI = haven::labelled_spss(sample(c(8001, 8019, 8101), n, replace = TRUE),
      labels = c("Abrera" = 8001, "Barcelona" = 8019, "L'Hospitalet" = 8101)
    ),
    SEXE = haven::labelled_spss(rows$ID_ANONIM %% 2 + 1, labels = c("Home" = 1, "Dona" = 2))
  )
  if (panel_weight) {
    data$PONDERA_PANEL <- structure(round(runif(n, 0.8, 1.2), 4), label = "Coeficient de ponderació del panel")
  }
  data
}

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
  # The published question catalogue is off unless a test serves one.
  withr::local_envvar(
    CEO_MCP_CACHE_DIR = withr::local_tempdir(.local_envir = env), CEO_MCP_QUESTIONS_URL = "none",
    .local_envir = env
  )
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

  .register$index <- NULL
  .register$merged <- NULL
  .register$questions <- NULL
  .register$questions_failed <- NULL

  local_mocked_bindings(
    http_get_json = function(url, query = list()) {
      if (grepl("gp4k-sxxn", url, fixed = TRUE)) {
        if (isTRUE(state$catalogue_down)) stop("Could not reach the REO register", call. = FALSE)
        return(merged_records())
      }
      state$queries[[length(state$queries) + 1]] <- query
      if (isTRUE(state$register_down)) stop("Could not reach the REO register", call. = FALSE)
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
