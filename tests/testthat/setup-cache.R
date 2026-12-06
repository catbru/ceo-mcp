# The tests never read or write the user's cache (register copy, downloaded
# files, question catalogue): the whole run uses an empty temporary one.
withr::local_envvar(
  CEO_MCP_CACHE_DIR = withr::local_tempdir(.local_envir = testthat::teardown_env()),
  .local_envir = testthat::teardown_env()
)
