# Study search over the local copy of the register: accents, word forms and
# synonyms, with the register's filters applied locally.

record <- function(reo, title, objectives = NULL, summary = NULL, descriptors = "NA", collection = "Òmnibus",
                   start = "2023-05-01T00:00:00.000", microdata = FALSE) {
  r <- list(
    reo = reo, t_tol_estudi = title, objectius = objectives, resum = summary, descriptors = descriptors,
    colleccio_estudi = collection, dia_inici_treball_de_camp = start, data_d_alta_al_reo = start,
    metodologia_enquesta = "Quantitativa"
  )
  if (microdata) r$microdades_1 <- list(url = paste0(DOCS, "REO", reo, "_microdades_anonimitzades.sav"))
  Filter(Negate(is.null), r)
}

# Studies shaped like the cases the literal search missed.
register_rows <- function() {
  list(
    record("1107", "Baròmetre climàtic de Catalunya. 2023",
      "Conèixer la percepció i comportament de la ciutadania i transició energètica",
      "Percepció de la ciutadania envers la transició energètica",
      microdata = TRUE
    ),
    record("1143", "Enquesta sobre postveritat i teories conspiratives. 2025", start = "2025-03-01T00:00:00.000", microdata = TRUE),
    record("717", "Baròmetre del clima de confiança del sector de l'Habitatge. 2012", descriptors = "Habitatge", start = "2012-01-01T00:00:00.000"),
    record("306", "Autodeterminació de les comunitats autònomes", "Opinió sobre la independència de Catalunya",
      descriptors = "Política", collection = "Sociopolítics", start = "1990-01-01T00:00:00.000"
    ),
    record("1145", "Baròmetre d'Opinió Política. 3a onada 2025", descriptors = "NA", collection = "Baròmetres", start = "2025-10-01T00:00:00.000", microdata = TRUE),
    record("562", "Post-test campanya de climatització. 2009", start = "2009-01-01T00:00:00.000"),
    record("690", "Enquesta sobre l'adaptació al canvi climàtic", "Adaptació al canvi climàtic", "Canvi climàtic i empreses", start = "2014-01-01T00:00:00.000")
  )
}

local_register <- function(rows = register_rows(), env = parent.frame()) {
  withr::local_envvar(
    CEO_MCP_CACHE_DIR = withr::local_tempdir(.local_envir = env), CEO_MCP_QUESTIONS_URL = "none",
    .local_envir = env
  )
  .register <- get(".register", envir = asNamespace("ceomcp"))
  .register$index <- list(value = ceomcp:::build_index(rows), expires = Sys.time() + 3600)
  .register$questions <- NULL
  .register$questions_failed <- NULL
  withr::defer(
    {
      .register$index <- NULL
      .register$questions <- NULL
      .register$questions_failed <- NULL
    },
    envir = env
  )
}

# A local question catalogue: a named list of REO -> named labels.
local_questions <- function(entries) {
  dir <- ceomcp:::question_catalogue_dir()
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  for (reo in names(entries)) {
    entry <- list(
      version = 1L, metadata = list(reo = reo, title = paste("Study", reo), file = "x.sav", file_index = 1L),
      stamp = Sys.time(), labels = entries[[reo]]
    )
    saveRDS(entry, file.path(dir, paste0(reo, ".rds")))
  }
}

question_fixture <- function() {
  list(
    "1145" = c(
      P25 = "Vol que Catalunya esdevingui un Estat independent?",
      P26 = "Votaria a favor de la independència de Catalunya en un referèndum?",
      P27 = "Grau d'acord: Catalunya hauria de ser un estat independent",
      P28 = "Creu que la independència milloraria l'economia?",
      EDAT = "Edat"
    ),
    "1143" = c(
      RELIGIO = "Amb independència que sigui practicant o no, quina és la seva religió?",
      EDAT = "Edat"
    ),
    "9999" = c(P1 = "Està a favor de la independència?")
  )
}

matched_variables <- function(res, reo) {
  row <- res$studies[[match(reo, reos(res))]]
  vapply(row$matched_questions, `[[`, character(1), "variable")
}

reos <- function(res) vapply(res$studies, `[[`, character(1), "reo")

test_that("words are stemmed and matched by their form", {
  stem <- ceomcp:::stem_word
  expect_equal(stem("climatica"), stem("climatic"))
  expect_equal(stem("habitatges"), stem("habitatge"))
  expect_equal(stem("enquestes"), stem("enquesta"))
  m <- ceomcp:::stem_matches
  expect_true(m(stem("conspiracio"), stem("conspiratives")))
  expect_true(m(stem("independencia"), stem("independentista")))
  expect_false(m(stem("habitatge"), stem("habitants")))
  expect_false(m("bop", "bopa"))
  # "Catalunya", in most titles and questions, is not "català".
  expect_false(m(stem("catala"), stem("catalunya")))
  expect_false(m(stem("catalunya"), stem("catala")))
  expect_true(m(stem("catala"), stem("catalans")))
  expect_true(m(stem("catalunya"), stem("catalunya")))
  expect_equal(ceomcp:::search_tokens("L'habitatge i la crisi"), c("habitatge", "crisi"))
})

test_that("search ignores accents and word forms", {
  local_register()
  expect_equal(reos(ceomcp:::local_search("independencia")), "306")
  expect_equal(reos(ceomcp:::local_search("independència")), "306")
  expect_equal(reos(ceomcp:::local_search("conspiració")), "1143")
  # A study naming the word in more fields ranks first.
  expect_equal(reos(ceomcp:::local_search("Climàtica"))[1:2], c("690", "1107"))
})

test_that("synonyms widen a search across languages", {
  local_register()
  expect_true("717" %in% reos(ceomcp:::local_search("vivienda")))
  expect_true("717" %in% reos(ceomcp:::local_search("housing")))
  res <- ceomcp:::local_search("canvi climàtic")
  expect_true(all(c("690", "1107") %in% reos(res)))
  # The words as typed rank before their synonyms.
  expect_equal(reos(res)[1], "690")
  expect_equal(res$search$interpreted_as[[1]]$term, "canvi climatic")
  expect_true("transicio energetica" %in% res$search$interpreted_as[[1]]$also_matches)
  expect_true("1145" %in% reos(ceomcp:::local_search("BOP 2025")))
})

test_that("a query with no full match falls back to partial matches, and no match explains itself", {
  local_register()
  res <- ceomcp:::local_search("independencia xyzzy")
  expect_equal(reos(res), "306")
  expect_match(res$search$matched, "some terms")
  res <- ceomcp:::local_search("xyzzy")
  expect_equal(res$total_matches, 0)
  expect_match(res$note, "not individual\\s+questions")
  expect_match(res$note, "all_merged")
})

test_that("filters are applied to the local copy", {
  local_register()
  expect_equal(reos(ceomcp:::local_search(descriptor = "Politica")), "306")
  expect_setequal(reos(ceomcp:::local_search(has_microdata = TRUE)), c("1107", "1143", "1145"))
  expect_setequal(reos(ceomcp:::local_search(year_from = 2025)), c("1143", "1145"))
  expect_equal(reos(ceomcp:::local_search(year_to = 1995)), "306")
  expect_equal(reos(ceomcp:::local_search(collection = "bop")), "1145")
  expect_equal(reos(ceomcp:::local_search("climatic", has_microdata = TRUE)), "1107")
  expect_length(reos(ceomcp:::local_search(ceo_own_only = TRUE)), 7)
})

test_that("results are ordered and paginated", {
  local_register()
  res <- ceomcp:::local_search(limit = 3)
  expect_equal(res$order, "newest")
  expect_equal(reos(res), c("1145", "1143", "1107"))
  expect_equal(res$next_offset, 3)
  res <- ceomcp:::local_search(limit = 3, offset = 6)
  expect_equal(reos(res), "306")
  expect_null(res$next_offset)
  expect_equal(reos(ceomcp:::local_search(order = "oldest", limit = 1)), "306")
  expect_equal(ceomcp:::local_search("climatic")$order, "relevance")
})

test_that("the register is kept on disk and read from there", {
  net <- local_fake_network()
  index <- ceomcp:::register_index()
  expect_length(index$studies, 4)
  path <- file.path(ceomcp:::cache_dir(), "register.json")
  expect_true(file.exists(path))
  n <- length(net$queries)
  .register <- get(".register", envir = asNamespace("ceomcp"))
  .register$index <- NULL
  expect_length(ceomcp:::register_index()$studies, 4)
  expect_equal(length(net$queries), n)
})

test_that("without the local copy the API's literal search is used", {
  local_fake_network()
  local_mocked_bindings(register_index = function() NULL)
  res <- ceomcp:::tool_search_studies(query = "Baròmetre")
  expect_match(res$search$mode, "literal")
  expect_equal(res$query$`$q`, "Baròmetre")
})

test_that("an unreachable register with a stale disk copy still searches", {
  net <- local_fake_network()
  ceomcp:::register_index()
  .register <- get(".register", envir = asNamespace("ceomcp"))
  .register$index <- NULL
  withr::local_envvar(CEO_MCP_REGISTRY_TTL = "0")
  net$register_down <- TRUE
  expect_length(ceomcp:::register_index()$studies, 4)
})

test_that("promoter, methodology and free-text collection filters are applied", {
  rows <- register_rows()
  rows[[2]]$promotors_estudi <- "Departament de Salut"
  rows[[3]]$metodologia_enquesta <- "Qualitativa"
  rows[[4]]$colleccio_estudi <- "Una col·lecció rara"
  local_register(rows)
  expect_equal(reos(ceomcp:::local_search(promoter = "salut")), "1143")
  expect_equal(reos(ceomcp:::local_search(methodology = "qualitative")), "717")
  expect_equal(reos(ceomcp:::local_search(collection = "rara")), "306")
})

test_that("alternative queries are searched and fused with the query", {
  local_register()
  res <- ceomcp:::local_search("canvi climàtic", alternative_queries = c("baròmetre climàtic", "transició energètica"))
  # 1107 is second for the query but found by every alternative.
  expect_equal(reos(res)[1], "1107")
  expect_true("690" %in% reos(res))
  expect_match(res$search$mode, "reciprocal rank fusion")
  expect_equal(vapply(res$search$queries, `[[`, "", "query"), c("canvi climàtic", "baròmetre climàtic", "transició energètica"))
  expect_equal(res$search$queries[[2]]$matches, 1)
  expect_equal(res$studies[[1]]$found_by, c("canvi climàtic", "baròmetre climàtic", "transició energètica"))
  # Each query adds at most 1, for its best study.
  scores <- vapply(res$studies, `[[`, numeric(1), "score")
  expect_false(is.unsorted(rev(scores)))
  expect_lte(scores[1], 3)
})

test_that("an alternative finds what the query misses", {
  local_register()
  res <- ceomcp:::local_search("xyzzy", alternative_queries = "conspiració")
  expect_equal(reos(res), "1143")
  expect_match(res$search$matched, "all terms of at least one query")
  expect_equal(res$search$queries[[1]]$matches, 0)
  # Alternatives work without a query.
  expect_equal(reos(ceomcp:::local_search(alternative_queries = c("conspiració", "fake news"))), "1143")
  # Filters apply to every query.
  expect_equal(reos(ceomcp:::local_search("canvi climàtic", alternative_queries = "transició energètica", has_microdata = TRUE)), "1107")
})

test_that("duplicate, empty and surplus alternatives are dropped", {
  local_register()
  res <- ceomcp:::local_search("canvi climàtic", alternative_queries = c("Canvi climatic", "", "de la"))
  expect_null(res$search$queries)
  expect_equal(res$search$interpreted_as[[1]]$term, "canvi climatic")
  res <- ceomcp:::local_search("clima", alternative_queries = as.list(paste("clima", 2001:2009)))
  expect_length(res$search$queries, 7)
})

test_that("the tool passes alternatives on, and the literal fallback says it ignores them", {
  local_register()
  res <- ceomcp:::tool_search_studies(query = "xyzzy", alternative_queries = list("conspiració"))
  expect_equal(reos(res), "1143")
  local_fake_network()
  local_mocked_bindings(register_index = function() NULL)
  res <- ceomcp:::tool_search_studies(query = "Baròmetre", alternative_queries = c("BOP"))
  expect_match(res$search$alternative_queries, "ignored")
})

test_that("alternatives are searched without the built-in synonyms", {
  local_register()
  # The query itself still expands synonyms; an alternative is the assistant's own expansion.
  expect_true("717" %in% reos(ceomcp:::local_search("housing")))
  res <- ceomcp:::local_search("xyzzy", alternative_queries = c("housing", "conspiració"))
  expect_equal(reos(res), "1143")
  expect_null(res$search$queries[[2]]$interpreted_as[[1]]$also_matches)
  # Also when the query is empty and an alternative comes first.
  res <- ceomcp:::local_search("", alternative_queries = c("housing", "conspiració"))
  expect_equal(reos(res), "1143")
})

test_that("a query matching few studies weighs more than a broad one", {
  local_register()
  # "climatic" matches 690, 1107 and 562; "transicio energetica" only 1107.
  res <- ceomcp:::local_search(alternative_queries = c("climàtic", "transició energètica"))
  expect_equal(reos(res)[1], "1107")
  broad <- vapply(res$studies, function(s) identical(s$found_by, "climàtic"), logical(1))
  expect_true(all(vapply(res$studies[broad], `[[`, numeric(1), "score") < 1))
})

# ------------------------------------------------- question labels in the search

test_that("question labels find studies whose description does not mention the topic", {
  local_register()
  local_questions(question_fixture())
  res <- ceomcp:::local_search("independència")
  expect_true(all(c("306", "1145", "1143") %in% reos(res)))
  # Four matching labels outrank a single passing mention.
  expect_lt(match("1145", reos(res)), match("1143", reos(res)))
  expect_equal(res$search$question_labels$studies, 2)
  expect_null(res$studies[[match("306", reos(res))]]$matched_questions)
})

test_that("each result lists at most three matching questions", {
  local_register()
  local_questions(question_fixture())
  res <- ceomcp:::local_search("independència")
  vars <- matched_variables(res, "1145")
  expect_length(vars, 3)
  expect_true(all(vars %in% c("P25", "P26", "P27", "P28")))
  expect_equal(matched_variables(res, "1143"), "RELIGIO")
  q <- res$studies[[match("1143", reos(res))]]$matched_questions[[1]]
  expect_match(q$label, "practicant")
})

test_that("a label matching every term makes a full match, but terms spread over labels do not", {
  local_register()
  local_questions(question_fixture())
  res <- ceomcp:::local_search("religió practicant")
  expect_equal(reos(res), "1143")
  expect_equal(res$search$matched, "all terms")
  res <- ceomcp:::local_search("religió edat")
  expect_match(res$search$matched, "some terms")
})

test_that("labels count in fused searches with alternative queries", {
  local_register()
  local_questions(question_fixture())
  res <- ceomcp:::local_search("xyzzy", alternative_queries = "referèndum")
  expect_equal(reos(res), "1145")
  expect_equal(res$studies[[1]]$found_by, "referèndum")
  expect_equal(matched_variables(res, "1145"), "P26")
})

test_that("long labels are shortened in the middle, keeping the item at their end", {
  local_register()
  long <- paste("P25. De cada una de les coses següents, digui", strrep("molt llarg ", 40), "Referèndum")
  local_questions(list("1145" = c(LLARG = long)))
  res <- ceomcp:::local_search("referèndum")
  label <- res$studies[[1]]$matched_questions[[1]]$label
  expect_lte(nchar(label), 160)
  expect_match(label, "^P25[.] De cada una")
  expect_match(label, " … ")
  expect_match(label, "Referèndum$")
})

test_that("without a question catalogue the search ignores labels", {
  local_register()
  res <- ceomcp:::local_search("referèndum")
  expect_equal(res$total_matches, 0)
  expect_null(res$search$question_labels)
  expect_match(res$note, "not individual[[:space:]]+questions")
})

test_that("with a catalogue, a failed search says that labels were searched too", {
  local_register()
  local_questions(question_fixture())
  res <- ceomcp:::local_search("xyzzy")
  expect_equal(res$total_matches, 0)
  expect_match(res$note, "question labels")
  expect_no_match(res$note, "not individual")
})

test_that("labels asked in most studies (demographics, fieldwork) do not make a study about a topic", {
  local_register()
  routine <- c(RELIGIO = "121. Amb independència que sigui practicant o no, quina és la seva religió?")
  others <- stats::setNames(rep(list(routine), 24), as.character(2001:2024))
  local_questions(c(others, list("1143" = c(RELIGIO = "77. Amb independència que sigui practicant o no, quina és la seva religió?"))))
  res <- ceomcp:::local_search("independència")
  expect_false("1143" %in% reos(res))
  # ceo_search_questions still finds it.
  expect_true("1143" %in% vapply(ceomcp:::search_questions("religió")$results, `[[`, character(1), "reo"))
})

test_that("routine labels are those shared by more than a quarter of the studies, ignoring item numbers", {
  r <- ceomcp:::routine_labels
  labels <- c("P1. Sexe", "2. Sexe", "3a. Edat", "Edat", "Referèndum")
  ids <- c("1", "2", "1", "2", "1")
  expect_equal(r(labels, ids, min_studies = 1), c(TRUE, TRUE, TRUE, TRUE, FALSE))
  expect_equal(r(labels, ids, min_studies = 2), rep(FALSE, 5))
  expect_equal(r(character(), character()), logical())
  # Open-answer companions of a question are the same question.
  labels <- c("77. Religió?", "121. Religió? Literals (variable anonimitzada)", "Religió? (Literals)")
  expect_equal(r(labels, c("1", "2", "3"), min_studies = 2), rep(TRUE, 3))
})
