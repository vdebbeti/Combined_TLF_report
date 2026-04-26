#!/usr/bin/env Rscript
# render.R - convenience script to knit report.Rmd with optional param overrides
#
# Usage (interactive):
#   source("render.R")
#
# Usage (command line):
#   Rscript render.R --study_id="STUDY-002" --report_type="CSR" --data_cutoff="2026-03-31"
#   Rscript render.R --study_id="STUDY-002" --include_domains="AE,LB,VS"
#   Rscript render.R --conversion_strategy="lo_only"
#   Rscript render.R --generate_pdf=true
#   Rscript render.R --generate_pdf=true --pdf_output_file="STUDY-002_dmc_safety_report_20260426.pdf"

get_script_dir <- function() {
  args <- commandArgs(trailingOnly = FALSE)
  file_arg <- "--file="
  match <- grep(paste0("^", file_arg), args, value = TRUE)
  if (length(match) > 0) {
    return(dirname(normalizePath(sub(file_arg, "", match[[1L]]), winslash = "/", mustWork = FALSE)))
  }
  normalizePath(getwd(), winslash = "/", mustWork = FALSE)
}

use_project_lib <- function(script_dir) {
  proj_lib <- file.path(script_dir, ".Rlibs")
  if (dir.exists(proj_lib)) {
    .libPaths(c(proj_lib, .libPaths()))
  }
}

script_dir <- get_script_dir()
setwd(script_dir)
use_project_lib(script_dir)

suppressPackageStartupMessages(library(rmarkdown))
source("R/pdf_export.R")

parse_args <- function(raw_args) {
  params <- list()
  for (arg in raw_args) {
    if (!grepl("^--", arg)) next
    parts <- strsplit(sub("^--", "", arg), "=", fixed = TRUE)[[1L]]
    if (length(parts) != 2L) {
      warning("Skipping malformed argument: ", arg)
      next
    }
    key <- trimws(parts[[1L]])
    val <- trimws(parts[[2L]])

    if (val %in% c("TRUE", "true"))  { params[[key]] <- TRUE;  next }
    if (val %in% c("FALSE", "false")){ params[[key]] <- FALSE; next }

    if (key %in% c("toc_depth", "display_order", "toc_title1_max_chars", "toc_title2_max_chars")) {
      iv <- suppressWarnings(as.integer(val))
      if (!is.na(iv)) { params[[key]] <- iv; next }
    }

    if (key == "include_domains") {
      if (val %in% c("null", "NULL", "")) {
        params[[key]] <- NULL
      } else {
        params[[key]] <- trimws(strsplit(val, ",", fixed = TRUE)[[1L]])
      }
      next
    }

    params[[key]] <- val
  }
  params
}

default_params <- list(
  study_id             = "STUDY-001",
  protocol_title       = "A Phase III Randomized Study of Test Drug vs Placebo in Patients with Advanced Disease",
  sponsor              = "PharmaCorp International",
  data_cutoff          = "2025-10-01",
  report_type          = "DMC",
  outputs_dir          = "./outputs/rtf/",
  manifest_file        = "./manifest.csv",
  toc_depth            = 3L,
  toc_title1_max_chars = 60L,
  toc_title2_max_chars = 100L,
  include_domains      = NULL,
  conversion_strategy  = "auto",
  generate_pdf         = FALSE,
  pdf_output_file      = NULL
)

raw_args     <- commandArgs(trailingOnly = TRUE)
cli_params   <- parse_args(raw_args)
final_params <- utils::modifyList(default_params, cli_params)

if (!final_params$report_type %in% c("DMC", "CSR")) {
  stop("report_type must be 'DMC' or 'CSR', got: ", final_params$report_type)
}

out_file <- paste0(
  gsub("[^a-zA-Z0-9_-]", "_", final_params$study_id), "_",
  tolower(final_params$report_type), "_safety_report_",
  format(Sys.Date(), "%Y%m%d"),
  ".html"
)

message("===============================================")
message("  Clinical Trial Safety Report Renderer")
message("===============================================")
message("  Study ID    : ", final_params$study_id)
message("  Report type : ", final_params$report_type)
message("  Data cutoff : ", final_params$data_cutoff)
message("  Domains     : ", if (is.null(final_params$include_domains)) "(all)" else paste(final_params$include_domains, collapse = ", "))
message("  Strategy    : ", final_params$conversion_strategy)
message("  PDF         : ", if (isTRUE(final_params$generate_pdf)) "enabled" else "disabled")
message("  Output      : ", out_file)
message("===============================================")

rmarkdown::render(
  input       = "report.Rmd",
  params      = final_params,
  output_file = out_file,
  output_dir  = ".",
  envir       = new.env(parent = globalenv()),
  quiet       = FALSE
)

message("Done. Output: ", normalizePath(out_file, mustWork = FALSE))

if (isTRUE(final_params$generate_pdf)) {
  pdf_file <- if (!is.null(final_params$pdf_output_file) &&
                  nzchar(trimws(final_params$pdf_output_file))) {
    final_params$pdf_output_file
  } else {
    sub("\\.html$", ".pdf", out_file, ignore.case = TRUE)
  }

  message("Generating PDF from HTML ...")
  render_pdf_from_html(out_file, pdf_file)
  message("Done. PDF Output: ", normalizePath(pdf_file, mustWork = FALSE))
}
