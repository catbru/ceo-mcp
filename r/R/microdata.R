# Loading microdata and reading their metadata. Weight detection and the
# "don't know / no answer" rules mirror microdata.py in the Python server, so
# that both servers exclude the same cases and report the same bases.
#
# SPSS files are read lazily: the metadata come from the file header, and each
# column is read the first time an analysis needs it. Merged files hold over a
# thousand variables and tens of thousands of cases; reading a few columns
# takes a couple of seconds where reading everything would take most of a
# gigabyte of memory.

WEIGHT_NAMES <- c("pondera", "ponderacio", "ponderador", "pes", "peso", "weight", "wgt", "pond", "factor")
WEIGHT_LABEL_PATTERN <- "\\b(pondera\\w*|ponderacio\\w*|weight\\w*|pes de|peso)\\b"
DK_NA_PATTERN <- paste0(
  "^\\s*(no ho sap|no sap|no ho se|no ho sabria|no contesta|no contestat|no respon|",
  "ns\\s*/?\\s*nc|ns|nc|no sabe|ns-nc|dk|na|don.?t know|no answer|refused)\\b"
)

# Sampling design variables, by priority, as in config.py of the Python server.
# In the face-to-face Baròmetres the primary sampling unit is the census
# section and the strata group sections by political similarity (CLUSTER_24 or
# CLUSTER_21, despite the name).
CLUSTER_VARIABLES <- c("SECCIO_TEORICA", "ID_RUTA")
STRATA_VARIABLES <- c("CLUSTER_24", "CLUSTER_21")

.datasets <- new.env(parent = emptyenv())
.datasets$items <- list()

normalise_text <- function(x) {
  x <- tolower(trimws(enc2utf8(as.character(x))))
  chartr("àáâäèéêëìíîïòóôöùúûüçñ·", "aaaaeeeeiiiioooouuuucn.", x)
}

is_dk_na_label <- function(label) {
  !is.na(label) & grepl(DK_NA_PATTERN, normalise_text(label), perl = TRUE)
}

# A dataset is an environment so that columns read later are kept.
new_dataset <- function(reo, title, url, meta, n_rows, reader = NULL, loaded = list(),
                        merged = FALSE, mtime = NA) {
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
    record <- register_record(ident)
    files <- microdata_files(record)
    if (!length(files)) {
      blocked("REO %s has no microdata in the register. Use ceo_read_document on the ceo server instead.", ident)
    }
    title <- record$t_tol_estudi
  } else {
    files <- lapply(c("sav", "csv"), function(f) list(url = paste0(MERGED_FILES_BASE, mid, ".", f), format = f))
    title <- MERGED_DATASETS[[mid]]
  }
  file <- choose_file(files, file_index)
  refresh <- if (is.null(mid)) NULL else as.numeric(Sys.getenv("CEO_MCP_MERGED_REFRESH", "86400"))
  path <- download_file(file$url, refresh_after = refresh)
  # A merged file downloaded again since it was loaded is read afresh.
  if (!is.null(cached) && identical(cached$mtime, file.mtime(path))) {
    return(cached)
  }
  ds <- read_microdata(path, file$format, ident, title, file$url, merged = !is.null(mid))
  keep <- max(1L, as.integer(Sys.getenv("CEO_MCP_MAX_DATASETS", "4")))
  .datasets$items <- utils::head(c(stats::setNames(list(ds), key), items[setdiff(names(items), key)]), keep)
  ds
}

read_microdata <- function(path, format, reo, title, url, merged = FALSE) {
  if (format == "zip") {
    path <- extract_zip(path)
    format <- tolower(tools::file_ext(path))
  }
  if (format %in% c("sav", "zsav")) {
    encoding <- NULL
    meta <- tryCatch(haven::read_sav(path, n_max = 0, user_na = TRUE), error = function(e) NULL)
    if (is.null(meta)) {
      encoding <- "latin1"
      meta <- haven::read_sav(path, n_max = 0, user_na = TRUE, encoding = encoding)
    }
    reader <- function(columns) {
      haven::read_sav(path, col_select = tidyselect::all_of(columns), user_na = TRUE, encoding = encoding)
    }
    # haven reports no row count without reading data; one column gives it.
    first <- reader(names(meta)[1])
    return(new_dataset(reo, title, url, meta, nrow(first),
      reader = reader, loaded = as.list(first), merged = merged, mtime = file.mtime(path)
    ))
  }
  if (format == "dta") {
    data <- haven::read_dta(path)
    ds <- as_ceo_dataset(data, reo, title, url, merged = merged)
    ds$mtime <- file.mtime(path)
    return(ds)
  }
  blocked(
    "Microdata format '%s' is not supported by the R server. Use file_index to choose a .sav file, or the ceo server.",
    format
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
  cols <- ds$variables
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
    "%s variable '%s' does not exist in %s.%s Call ceo_list_variables on the ceo server to find the exact name.",
    role, name, source_label(ds), hint
  )
}

source_label <- function(ds) if (isTRUE(ds$merged)) paste("merged dataset", ds$reo) else paste("REO", ds$reo)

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
