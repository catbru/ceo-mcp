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
  withr::local_envvar(CEO_MCP_CACHE_DIR = withr::local_tempdir(.local_envir = env), .local_envir = env)
  .register <- get(".register", envir = asNamespace("ceomcp"))
  .register$index <- list(value = ceomcp:::build_index(rows), expires = Sys.time() + 3600)
  withr::defer(.register$index <- NULL, envir = env)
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
