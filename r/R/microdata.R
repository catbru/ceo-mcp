# Loading microdata and reading their metadata. Weight detection and the
# "don't know / no answer" rules mirror microdata.py in the Python server, so
# that both servers exclude the same cases and report the same bases.

WEIGHT_NAMES <- c("pondera", "ponderacio", "ponderador", "pes", "peso", "weight", "wgt", "pond", "factor")
WEIGHT_LABEL_PATTERN <- "\\b(pondera\\w*|ponderacio\\w*|weight\\w*|pes de|peso)\\b"
DK_NA_PATTERN <- paste0(
  "^\\s*(no ho sap|no sap|no ho se|no ho sabria|no contesta|no contestat|no respon|",
  "ns\\s*/?\\s*nc|ns|nc|no sabe|ns-nc|dk|na|don.?t know|no answer|refused)\\b"
)

.datasets <- new.env(parent = emptyenv())
.datasets$items <- list()

normalise_text <- function(x) {
  x <- tolower(trimws(enc2utf8(as.character(x))))
  chartr("àáâäèéêëìíîïòóôöùúûüçñ·", "aaaaeeeeiiiioooouuuucn.", x)
}

is_dk_na_label <- function(label) {
  !is.na(label) & grepl(DK_NA_PATTERN, normalise_text(label), perl = TRUE)
}

#' Wrap a data frame read with haven as a CEO dataset.
as_ceo_dataset <- function(data, reo, title = NULL, url = NA_character_) {
  structure(list(reo = as.character(reo), title = title, url = url, data = data), class = "ceo_dataset")
}

#' Load the microdata of a study, downloading them if needed.
load_study <- function(reo, file_index = NULL) {
  reo <- normalise_reo(reo)
  key <- paste0(reo, ":", if (is.null(file_index)) "" else file_index)
  items <- .datasets$items
  if (!is.null(items[[key]])) {
    .datasets$items <- c(items[key], items[setdiff(names(items), key)])
    return(items[[key]])
  }
  record <- register_record(reo)
  files <- microdata_files(record)
  if (!length(files)) {
    blocked("REO %s has no microdata in the register. Use ceo_read_document on the ceo server instead.", reo)
  }
  file <- choose_file(files, file_index)
  data <- read_microdata(download_file(file$url), file$format)
  ds <- as_ceo_dataset(data, reo, record$t_tol_estudi, file$url)
  keep <- max(1L, as.integer(Sys.getenv("CEO_MCP_MAX_DATASETS", "4")))
  .datasets$items <- utils::head(c(stats::setNames(list(ds), key), items), keep)
  ds
}

read_microdata <- function(path, format) {
  if (format == "zip") {
    path <- extract_zip(path)
    format <- tolower(tools::file_ext(path))
  }
  switch(format,
    sav = ,
    zsav = tryCatch(
      haven::read_sav(path, user_na = TRUE),
      error = function(e) haven::read_sav(path, user_na = TRUE, encoding = "latin1")
    ),
    dta = haven::read_dta(path),
    blocked(
      "Microdata format '%s' is not supported by the R server. Use file_index to choose a .sav file, or the ceo server.",
      format
    )
  )
}

# Same target as _extract_zip in the Python server, so extracted files are shared.
extract_zip <- function(path) {
  members <- utils::unzip(path, list = TRUE)$Name
  members <- members[grepl("\\.(sav|zsav|dta)$", members, ignore.case = TRUE)]
  if (!length(members)) {
    blocked("The zip archive contains no .sav or .dta file.")
  }
  member <- members[order(match(tolower(tools::file_ext(members)), c("sav", "zsav", "dta")))][1]
  target_dir <- sub("\\.zip$", "", path, ignore.case = TRUE)
  out <- file.path(target_dir, basename(member))
  if (!file.exists(out)) {
    dir.create(target_dir, recursive = TRUE, showWarnings = FALSE)
    utils::unzip(path, files = member, exdir = target_dir, junkpaths = TRUE)
  }
  out
}

# ------------------------------------------------------------------ variables

resolve_var <- function(ds, name, role) {
  cols <- names(ds$data)
  if (name %in% cols) {
    return(name)
  }
  hit <- cols[tolower(cols) == tolower(name)]
  if (length(hit)) {
    return(hit[1])
  }
  distance <- drop(utils::adist(tolower(name), tolower(cols)))
  close <- cols[order(distance)][sort(distance) <= max(1, nchar(name) %/% 5)]
  prefix <- if (nchar(name) >= 3) cols[startsWith(tolower(cols), tolower(name))] else character()
  similar <- utils::head(unique(c(close, prefix)), 8)
  hint <- if (length(similar)) paste0(" Similar names: ", paste(similar, collapse = ", "), ".") else ""
  blocked(
    "%s variable '%s' does not exist in REO %s.%s Call ceo_list_variables on the ceo server to find the exact name.",
    role, name, ds$reo, hint
  )
}

# Codes as plain numbers, keeping SPSS user-missing values (haven reports them as NA).
codes_of <- function(x) {
  if (is.character(x)) {
    return(x)
  }
  as.numeric(unclass(x))
}

value_labels <- function(x) {
  labs <- attr(x, "labels", exact = TRUE)
  if (is.null(labs)) {
    return(stats::setNames(character(), character()))
  }
  stats::setNames(names(labs), as.character(as.numeric(labs)))
}

variable_label <- function(x) {
  lab <- attr(x, "label", exact = TRUE)
  if (is.null(lab)) NA_character_ else lab
}

is_declared_missing <- function(x) {
  v <- codes_of(x)
  out <- rep(FALSE, length(v))
  na_values <- attr(x, "na_values", exact = TRUE)
  na_range <- attr(x, "na_range", exact = TRUE)
  if (!is.null(na_values)) out <- out | v %in% na_values
  if (!is.null(na_range)) out <- out | (!is.na(v) & v >= na_range[1] & v <= na_range[2])
  out
}

format_code <- function(v) {
  ifelse(is.na(v), NA_character_, format(v, scientific = FALSE, trim = TRUE, drop0trailing = TRUE))
}

# Labelled codes in label order, then any unlabelled codes in numeric order.
sorted_codes <- function(values, labels) {
  present <- unique(values[!is.na(values)])
  labelled <- suppressWarnings(as.numeric(names(labels)))
  ordered <- labelled[labelled %in% present]
  c(ordered, sort(setdiff(present, ordered)))
}

detect_weight <- function(ds) {
  df <- ds$data
  numeric <- names(df)[vapply(df, function(x) is.numeric(codes_of(x)), logical(1))]
  plausible <- function(var) {
    s <- codes_of(df[[var]])
    s <- s[!is.na(s)]
    length(s) > 0 && all(s >= 0) && !length(attr(df[[var]], "labels", exact = TRUE)) &&
      (length(unique(s)) > 1 || s[1] == 1)
  }
  norm <- normalise_text(numeric)
  for (cand in WEIGHT_NAMES) {
    hit <- numeric[norm == cand]
    if (length(hit) && plausible(hit[1])) return(hit[1])
  }
  for (i in seq_along(numeric)) {
    if (grepl("^(pondera|weight|pes_)", norm[i]) && plausible(numeric[i])) return(numeric[i])
  }
  for (var in numeric) {
    lab <- variable_label(df[[var]])
    if (!is.na(lab) && grepl(WEIGHT_LABEL_PATTERN, normalise_text(lab), perl = TRUE) && plausible(var)) {
      return(var)
    }
  }
  NULL
}
