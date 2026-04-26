# R/pdf_export.R -- shared HTML-to-PDF export helper
#
# Requires: pagedown >= 0.20  +  Google Chrome installed on the machine.
# pagedown::chrome_print() uses Chrome's native print-to-PDF pipeline and
# produces a properly-paginated, multi-page PDF.
#
# webshot2::webshot() is a *screenshot* tool (PNG/JPEG only).  Passing a .pdf
# path to webshot2 does NOT produce a valid PDF document, so that package is
# intentionally not used here.

render_pdf_from_html <- function(html_file, pdf_file) {
  html_abs <- normalizePath(html_file, mustWork = TRUE)
  pdf_abs  <- normalizePath(pdf_file, mustWork = FALSE)
  html_for_print <- html_abs
  tmp_html <- NULL

  if (!requireNamespace("pagedown", quietly = TRUE)) {
    stop(
      "PDF generation requires the 'pagedown' package and Google Chrome.\n",
      "  install.packages('pagedown')\n",
      "Google Chrome must also be installed:\n",
      "  https://www.google.com/chrome/"
    )
  }

  # Verify Chrome is locatable before attempting the print job.
  chrome <- tryCatch(pagedown::find_chrome(), error = function(e) NULL)
  if (is.null(chrome) || !nzchar(chrome)) {
    stop(
      "pagedown could not find Google Chrome.\n",
      "Install Chrome from https://www.google.com/chrome/\n",
      "Or set the PAGEDOWN_CHROME environment variable to the Chrome executable path."
    )
  }

  # Ensure PDF export does not miss off-screen images from older HTML files
  # that were authored with loading="lazy".
  html_lines <- tryCatch(
    readLines(html_abs, warn = FALSE, encoding = "UTF-8"),
    error = function(e) NULL
  )
  if (!is.null(html_lines)) {
    patched_lines <- gsub(
      "loading\\s*=\\s*['\"]lazy['\"]",
      "loading=\"eager\"",
      html_lines,
      ignore.case = TRUE,
      perl = TRUE
    )
    if (!identical(html_lines, patched_lines)) {
      tmp_html <- tempfile(fileext = ".html")
      writeLines(patched_lines, tmp_html, useBytes = TRUE)
      html_for_print <- tmp_html
      on.exit(unlink(tmp_html), add = TRUE)
    }
  }

  pagedown::chrome_print(
    input  = html_for_print,
    output = pdf_abs,
    browser = chrome,
    wait = 8,
    outline = TRUE
  )
  invisible(pdf_abs)
}
