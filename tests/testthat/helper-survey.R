# A synthetic face-to-face survey shared by the analysis and metadata tests.

make_survey_data <- function(n = 400) {
  set.seed(3)
  data.frame(
    P1 = haven::labelled_spss(sample(c(1, 2, 98), n, replace = TRUE, prob = c(0.5, 0.4, 0.1)),
      labels = c("Sí" = 1, "No" = 2, "No ho sap" = 98)
    ),
    A = haven::labelled_spss(sample(0:10, n, replace = TRUE), labels = c("Gens" = 0, "Molt" = 10, "No ho sap" = 98)),
    B = haven::labelled_spss(sample(c(0:10, 98), n, replace = TRUE), labels = c("Gens" = 0, "Molt" = 10, "No ho sap" = 98)),
    SEXE = haven::labelled_spss(rep(1:2, length.out = n) * 1, labels = c("Home" = 1, "Dona" = 2)),
    EDAT_GR = haven::labelled_spss(rep(c(1, 2, 3), length.out = n), labels = c("18-34" = 1, "35-64" = 2, "65+" = 3)),
    PROVINCIA = haven::labelled_spss(c(rep(1, n - 30), rep(2, 25), rep(3, 5)), labels = c("Barcelona" = 1, "Girona" = 2, "Lleida" = 3)),
    INT_PARLAMENT_VOT = haven::labelled_spss(sample(1:4, n, replace = TRUE), labels = c("ERC" = 1, "PSC" = 2, "Junts" = 3, "PP" = 4)),
    INT_PARLAMENT_VOT_R = haven::labelled_spss(sample(1:3, n, replace = TRUE), labels = c("ERC" = 1, "PSC" = 2, "Altres" = 3)),
    PONDERA = round(runif(n, 0.5, 1.5), 4),
    SECCIO_TEORICA = sprintf("08019%05d", rep(1:40, length.out = n)),
    CLUSTER_24 = rep(1:4, length.out = n) * 1
  )
}

survey_ds <- function(data = make_survey_data()) as_ceo_dataset(data, "9999", "Prova")

# The longitudinal panel as a merged dataset (see make_panel()).
panel_ds <- function(...) as_ceo_dataset(make_panel(...), "longitudinal", "Panel de prova", merged = TRUE)
