# Network access, kept to three functions so that tests can replace them.

http_request <- function(url) {
  req <- httr2::request(url)
  req <- httr2::req_user_agent(req, "ceo-mcp (+https://github.com/jordi-munoz/ceo-mcp)")
  req <- httr2::req_error(req, is_error = function(resp) FALSE)
  # The Socrata token belongs to the register's portal: never send it elsewhere.
  if (nzchar(socrata_token()) && identical(url_host(url), REGISTRY_DOMAIN)) {
    req <- httr2::req_headers(req, "X-App-Token" = socrata_token())
  }
  req
}

url_host <- function(url) sub("^https?://([^/?#]+).*$", "\\1", url)

# GET a JSON resource with query parameters; returns the parsed body.
http_get_json <- function(url, query = list()) {
  req <- httr2::req_timeout(httr2::req_url_query(http_request(url), !!!query), http_timeout())
  resp <- tryCatch(httr2::req_perform(req), error = function(e) {
    stop("Could not reach the REO register: ", conditionMessage(e), call. = FALSE)
  })
  if (httr2::resp_status(resp) != 200) {
    stop("REO register returned HTTP ", httr2::resp_status(resp), ": ",
      substr(httr2::resp_body_string(resp), 1, 300),
      call. = FALSE
    )
  }
  httr2::resp_body_json(resp, simplifyVector = FALSE)
}

# Version of a file on the server: its Last-Modified and Content-Length
# headers, or NULL if the server cannot be reached.
http_head <- function(url) {
  req <- httr2::req_timeout(httr2::req_method(http_request(url), "HEAD"), http_timeout())
  resp <- tryCatch(httr2::req_perform(req), error = function(e) NULL)
  if (is.null(resp) || httr2::resp_status(resp) != 200) {
    return(NULL)
  }
  list(
    last_modified = httr2::resp_header(resp, "last-modified"),
    content_length = httr2::resp_header(resp, "content-length")
  )
}

# Download a file to `path`, failing if it exceeds the size limit.
http_download <- function(url, path) {
  version <- http_head(url)
  size <- suppressWarnings(as.numeric(version$content_length))
  if (length(size) && !is.na(size) && size > max_download_bytes()) {
    stop(sprintf("File exceeds the download limit of %d MB: %s", max_download_bytes() %/% 1024^2, url), call. = FALSE)
  }
  req <- httr2::req_timeout(http_request(url), download_timeout())
  resp <- tryCatch(httr2::req_perform(req, path = path), error = function(e) {
    stop("Download failed: ", url, ": ", conditionMessage(e), call. = FALSE)
  })
  if (httr2::resp_status(resp) != 200) {
    stop("Download failed with HTTP ", httr2::resp_status(resp), ": ", url, call. = FALSE)
  }
  version %||% list(last_modified = NULL, content_length = as.character(file.size(path)))
}

`%||%` <- function(a, b) if (is.null(a)) b else a
