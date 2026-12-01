# Loading microdata and reading their metadata.
#
# SPSS files are the preferred source because they carry variable labels, value
# labels and declared missing values. They are read lazily: the metadata come
# from the file header, and each column is read the first time an analysis
# needs it. Merged files hold over a thousand variables and tens of thousands
# of cases; reading a few columns takes a couple of seconds where reading
# everything would take most of a gigabyte of memory. CSV files are supported
# as a fallback but contain only codes.

WEIGHT_NAMES <- c("pondera", "ponderacio", "ponderador", "pes", "peso", "weight", "wgt", "pond", "factor")
WEIGHT_LABEL_PATTERN <- "\\b(pondera\\w*|ponderacio\\w*|weight\\w*|pes de|peso)\\b"
DK_NA_PATTERN <- paste0(
  "^\\s*(no ho sap|no sap|no ho se|no ho sabria|no contesta|no contestat|no respon|",
  "ns\\s*/?\\s*nc|ns|nc|no sabe|ns-nc|dk|na|don.?t know|no answer|refused)\\b"
)

.datasets <- new.env(parent = emptyenv())
.datasets$items <- list()

# Lower case without accents, one character for one character.
normalise_text_keep_length <- function(x) {
  chartr("àáâäèéêëìíîïòóôöùúûüçñ·’", "aaaaeeeeiiiioooouuuucn.'", tolower(enc2utf8(as.character(x))))
}

normalise_text <- function(x) trimws(normalise_text_keep_length(x))

is_dk_na_label <- function(label) {
  !is.na(label) & grepl(DK_NA_PATTERN, normalise_text(label), perl = TRUE)
}

# A dataset is an environment so that columns read later are kept.
new_dataset <- function(reo, title, url, meta, n_rows, reader = NULL, loaded = list(),
                        merged = FALSE, mtime = NA, notes = character()) {
  ds <- new.env(parent = emptyenv())
  ds$reo <- as.character(reo)
  ds$title <- title
  ds$url <- url
  ds$meta <- meta
  ds$variables <- names(meta)
  ds$n_rows <- n_rows
  ds$reader <- reader
  ds$loaded <- loaded
  ds$merged <- merged
  ds$mtime <- mtime
  ds$notes <- notes
  class(ds) <- "ceo_dataset"
  ds
}

#' Wrap a data frame read with haven as a CEO dataset with every column in memory.
as_ceo_dataset <- function(data, reo, title = NULL, url = NA_character_, merged = FALSE) {
  new_dataset(reo, title, url, data[0, , drop = FALSE], nrow(data), loaded = as.list(data), merged = merged)
}

# The given columns as a named list, reading from the file those not yet in memory.
ds_frame <- function(ds, columns) {
  columns <- unique(columns)
  missing <- setdiff(columns, names(ds$loaded))
  if (length(missing)) {
    new <- ds$reader(missing)
    for (col in missing) ds$loaded[[col]] <- new[[col]]
  }
  ds$loaded[columns]
}

ds_col <- function(ds, name) ds_frame(ds, name)[[1]]

source_label <- function(ds) if (isTRUE(ds$merged)) paste("merged dataset", ds$reo) else paste("REO", ds$reo)

merged_files <- function(id) {
  lapply(c("sav", "csv"), function(f) list(field = paste0("merged_", f), url = paste0(MERGED_FILES_BASE, id, ".", f), format = f))
}

choose_file <- function(files, index = NULL) {
  if (!is.null(index)) {
    if (index < 1 || index > length(files)) {
      blocked("file_index must be between 1 and %d.", length(files))
    }
    return(files[[index]])
  }
  rank <- vapply(files, function(f) {
    i <- match(f$format, FORMAT_PREFERENCE)
    if (is.na(i)) 99L else i
  }, integer(1))
  files[[order(rank)[1]]]
}

#' Load the microdata of a study or merged dataset, downloading them if needed.
load_study <- function(reo, file_index = NULL) {
  mid <- merged_id(reo)
  ident <- if (is.null(mid)) normalise_reo(reo) else mid
  key <- paste0(ident, ":", if (is.null(file_index)) "" else file_index)
  items <- .datasets$items
  cached <- items[[key]]
  if (!is.null(cached) && is.null(mid)) {
    .datasets$items <- c(items[key], items[setdiff(names(items), key)])
    return(cached)
  }
  if (is.null(mid)) {
    study <- get_study(ident)
    if (!study$has_microdata) {
      blocked(
        "REO %s has no microdata in the register. Available documents: %s. Use ceo_read_document instead.",
        ident, if (length(study$documents)) paste(names(study$documents), collapse = ", ") else "none"
      )
    }
    files <- study$microdata
    title <- study$title
  } else {
    files <- merged_files(mid)
    title <- MERGED_DATASETS[[mid]][["title"]]
  }
  file <- choose_file(files, file_index)
  path <- download_file(file$url, refresh_after = if (is.null(mid)) NULL else merged_refresh())
  # A merged file downloaded again since it was loaded is read afresh.
  if (!is.null(cached) && identical(cached$mtime, file.mtime(path))) {
    return(cached)
  }
  ds <- read_microdata(path, file$format, ident, title, file$url, merged = !is.null(mid))
  .datasets$items <- utils::head(c(stats::setNames(list(ds), key), items[setdiff(names(items), key)]), max_datasets())
  ds
}

read_microdata <- function(path, format, reo, title, url, merged = FALSE) {
  if (format == "zip") {
    path <- extract_zip(path)
    format <- tolower(tools::file_ext(path))
  }
  if (format %in% c("sav", "zsav")) {
    encoding <- NULL
    notes <- character()
    meta <- tryCatch(haven::read_sav(path, n_max = 0, user_na = TRUE), error = function(e) NULL)
    if (is.null(meta)) {
      encoding <- "latin1"
      notes <- "File read with encoding latin1."
      meta <- tryCatch(
        haven::read_sav(path, n_max = 0, user_na = TRUE, encoding = encoding),
        error = function(e) blocked("Could not read SPSS file: %s", conditionMessage(e))
      )
    }
    reader <- function(columns) {
      haven::read_sav(path, col_select = tidyselect::all_of(columns), user_na = TRUE, encoding = encoding)
    }
    # haven reports no row count without reading data; one column gives it.
    first <- reader(names(meta)[1])
    return(new_dataset(reo, title, url, meta, nrow(first),
      reader = reader, loaded = as.list(first), merged = merged, mtime = file.mtime(path), notes = notes
    ))
  }
  if (format %in% c("dta", "csv")) {
    data <- if (format == "dta") haven::read_dta(path) else read_csv_file(path)
    ds <- as_ceo_dataset(data, reo, title, url, merged = merged)
    ds$mtime <- file.mtime(path)
    if (format == "csv") ds$notes <- "CSV file: no variable labels, value labels or declared missing values are available."
    return(ds)
  }
  blocked("Microdata format '%s' is not supported. Use file_index to choose a .sav or .csv file if one exists.", format)
}

read_csv_file <- function(path) {
  first <- readLines(path, n = 1, warn = FALSE, encoding = "UTF-8")
  sep <- if (lengths(regmatches(first, gregexpr(";", first))) > lengths(regmatches(first, gregexpr(",", first)))) ";" else ","
  for (encoding in c("UTF-8-BOM", "latin1")) {
    data <- tryCatch(
      utils::read.csv(path, sep = sep, fileEncoding = encoding, check.names = FALSE, stringsAsFactors = FALSE),
      error = function(e) NULL
    )
    if (!is.null(data)) return(data)
  }
  blocked("Could not read CSV file.")
}

# Same target as the Python server used, so extracted files are shared.
extract_zip <- function(path) {
  members <- utils::unzip(path, list = TRUE)$Name
  members <- members[grepl("\\.(sav|zsav|dta|csv)$", members, ignore.case = TRUE)]
  if (!length(members)) {
    blocked("The zip archive contains no .sav, .dta or .csv file.")
  }
  member <- members[order(match(tolower(tools::file_ext(members)), c("sav", "zsav", "dta", "csv")))][1]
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
  cols <- ds$variables
  if (name %in% cols) {
    return(name)
  }
  hit <- cols[tolower(cols) == tolower(name)]
  if (length(hit)) {
    return(hit[1])
  }
  similar <- similar_variables(ds, name)
  hint <- if (length(similar)) paste0(" Similar names: ", paste(similar, collapse = ", "), ".") else ""
  blocked(
    "%s variable '%s' does not exist in %s.%s Call ceo_list_variables to find the exact name.",
    role, name, source_label(ds), hint
  )
}

similar_variables <- function(ds, name, n = 8) {
  cols <- ds$variables
  distance <- drop(utils::adist(tolower(name), tolower(cols)))
  close <- cols[order(distance)][sort(distance) <= max(1, nchar(name) %/% 5)]
  prefix <- if (nchar(name) >= 3) cols[startsWith(tolower(cols), tolower(name))] else character()
  utils::head(unique(c(close, prefix)), n)
}

# Codes as plain numbers, keeping SPSS user-missing values (haven reports them as NA).
codes_of <- function(x) {
  if (is.character(x)) {
    return(x)
  }
  as.numeric(unclass(x))
}

# Metadata come from the zero-row header, which keeps haven's attributes.
value_labels <- function(ds, var) {
  labs <- attr(ds$meta[[var]], "labels", exact = TRUE)
  if (is.null(labs)) {
    return(stats::setNames(character(), character()))
  }
  stats::setNames(names(labs), as.character(as.numeric(labs)))
}

variable_label <- function(ds, var) {
  lab <- attr(ds$meta[[var]], "label", exact = TRUE)
  if (is.null(lab)) NA_character_ else lab
}

is_numeric_var <- function(ds, var) is.numeric(codes_of(ds$meta[[var]]))

declared_missing <- function(ds, var) {
  na_values <- attr(ds$meta[[var]], "na_values", exact = TRUE)
  na_range <- attr(ds$meta[[var]], "na_range", exact = TRUE)
  c(
    lapply(na_values, function(v) list(lo = v, hi = v)),
    if (!is.null(na_range)) list(list(lo = na_range[1], hi = na_range[2]))
  )
}

is_declared_missing <- function(ds, var, values) {
  out <- rep(FALSE, length(values))
  na_values <- attr(ds$meta[[var]], "na_values", exact = TRUE)
  na_range <- attr(ds$meta[[var]], "na_range", exact = TRUE)
  if (!is.null(na_values)) out <- out | values %in% na_values
  if (!is.null(na_range)) out <- out | (!is.na(values) & values >= na_range[1] & values <= na_range[2])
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

search_variables <- function(ds, query = NULL, include_value_labels = FALSE) {
  terms <- if (is.null(query)) character() else strsplit(normalise_text(query), "\\s+")[[1]]
  terms <- terms[nzchar(terms)]
  out <- list()
  for (var in ds$variables) {
    label <- variable_label(ds, var)
    labels <- value_labels(ds, var)
    haystack <- paste(normalise_text(var), normalise_text(if (is.na(label)) "" else label))
    if (include_value_labels) haystack <- paste(haystack, paste(normalise_text(labels), collapse = " "))
    if (all(vapply(terms, function(t) grepl(t, haystack, fixed = TRUE), logical(1)))) {
      out[[length(out) + 1]] <- list(name = var, label = if (is.na(label)) NULL else label, n_value_labels = length(labels))
    }
  }
  out
}

describe_variable <- function(ds, var, max_labels = 60) {
  x <- ds_col(ds, var)
  v <- codes_of(x)
  labels <- value_labels(ds, var)
  measure <- attr(ds$meta[[var]], "measure", exact = TRUE)
  info <- list(
    name = var,
    label = variable_label(ds, var),
    measure = measure,
    type = if (is.character(v)) "text" else "numeric",
    n_nonmissing = sum(!is.na(v) & (if (is.character(v)) nzchar(trimws(v)) else TRUE))
  )
  if (length(labels)) {
    shown <- utils::head(seq_along(labels), max_labels)
    info$value_labels <- lapply(shown, function(i) {
      list(code = as.numeric(names(labels)[i]), label = unname(labels[i]), dk_na = is_dk_na_label(labels[i]))
    })
    if (length(labels) > max_labels) info$value_labels_truncated <- length(labels) - max_labels
  } else if (is.numeric(v) && any(!is.na(v))) {
    info$range <- range(v, na.rm = TRUE)
    info$n_distinct <- length(unique(v[!is.na(v)]))
  }
  missing <- declared_missing(ds, var)
  if (length(missing)) info$declared_missing <- missing
  info
}

design_variables <- function(ds) {
  found <- list(
    cluster = intersect(CLUSTER_VARIABLES, ds$variables),
    strata = intersect(STRATA_VARIABLES, ds$variables)
  )
  Filter(length, found)
}

detect_weight <- function(ds) {
  numeric <- ds$variables[vapply(ds$variables, function(v) is_numeric_var(ds, v), logical(1))]
  plausible <- function(var) {
    if (length(attr(ds$meta[[var]], "labels", exact = TRUE))) {
      return(FALSE)
    }
    s <- codes_of(ds_col(ds, var))
    s <- s[!is.na(s)]
    length(s) > 0 && all(s >= 0) && (length(unique(s)) > 1 || s[1] == 1)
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
    lab <- variable_label(ds, var)
    if (!is.na(lab) && grepl(WEIGHT_LABEL_PATTERN, normalise_text(lab), perl = TRUE) && plausible(var)) {
      return(var)
    }
  }
  NULL
}
