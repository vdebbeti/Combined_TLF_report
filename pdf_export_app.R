#!/usr/bin/env Rscript
# Standalone UI to render safety report HTML and export PDFs.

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

app_dir <- get_script_dir()
setwd(app_dir)
use_project_lib(app_dir)

suppressPackageStartupMessages({
  library(shiny)
  library(rmarkdown)
})

source(file.path("R", "pdf_export.R"))

default_pdf_name <- function(html_file) {
  if (is.null(html_file) || !nzchar(html_file)) return("")
  sub("\\.html$", ".pdf", basename(html_file), ignore.case = TRUE)
}

list_html_reports <- function() {
  files <- list.files(".", pattern = "\\.html$", ignore.case = TRUE)
  files[order(files, decreasing = TRUE)]
}

make_output_name <- function(study_id, report_type) {
  paste0(
    gsub("[^a-zA-Z0-9_-]", "_", study_id), "_",
    tolower(report_type), "_safety_report_",
    format(Sys.Date(), "%Y%m%d"),
    ".html"
  )
}

default_render_params <- list(
  study_id = "STUDY-001",
  protocol_title = "A Phase III Randomized Study of Test Drug vs Placebo in Patients with Advanced Disease",
  sponsor = "PharmaCorp International",
  data_cutoff = "2025-10-01",
  report_type = "DMC",
  outputs_dir = "./outputs/rtf/",
  manifest_file = "./manifest.csv",
  toc_depth = 3L,
  toc_title1_max_chars = 60L,
  toc_title2_max_chars = 100L,
  include_domains = NULL,
  conversion_strategy = "auto"
)

ui <- fluidPage(
  titlePanel("Safety Report PDF Tool"),
  tabsetPanel(
    tabPanel(
      "Render Report + PDF",
      br(),
      fluidRow(
        column(
          4,
          textInput("study_id", "Study ID", value = default_render_params$study_id),
          selectInput("report_type", "Report Type", choices = c("DMC", "CSR"), selected = default_render_params$report_type),
          textInput("data_cutoff", "Data Cutoff (YYYY-MM-DD)", value = default_render_params$data_cutoff),
          textInput("include_domains", "Include Domains (comma-separated, optional)", value = ""),
          selectInput("conversion_strategy", "Conversion Strategy",
            choices = c("auto", "magick_only", "lo_only", "lo_preferred"),
            selected = default_render_params$conversion_strategy
          ),
          textInput("pdf_output_file", "PDF File Name (optional)", value = ""),
          actionButton("render_pdf", "Render HTML + PDF", class = "btn-primary")
        ),
        column(
          8,
          tags$p("Use this tab to render report.Rmd and generate PDF in one click."),
          tags$p("HTML and PDF will be written in the safety-report project folder."),
          tags$hr(),
          verbatimTextOutput("render_status")
        )
      )
    ),
    tabPanel(
      "Export Existing HTML to PDF",
      br(),
      fluidRow(
        column(
          8,
          tags$p("Select an existing HTML report and generate a PDF with a custom file name.")
        )
      ),
      fluidRow(
        column(
          6,
          selectInput("html_file", "HTML Report", choices = list_html_reports())
        ),
        column(
          2,
          br(),
          actionButton("refresh", "Refresh")
        )
      ),
      fluidRow(
        column(
          8,
          textInput("pdf_name", "PDF File Name", value = "")
        )
      ),
      fluidRow(
        column(
          8,
          actionButton("generate", "Generate PDF", class = "btn-primary"),
          tags$span(style = "margin-left: 12px; color: #4b5563;", "Output is saved in the current project folder.")
        )
      ),
      fluidRow(
        column(
          10,
          tags$hr(),
          verbatimTextOutput("status")
        )
      )
    )
  )
)

server <- function(input, output, session) {
  status_text <- reactiveVal("Ready.")
  render_status_text <- reactiveVal("Ready.")

  observeEvent(input$refresh, {
    choices <- list_html_reports()
    updateSelectInput(session, "html_file",
      choices = choices,
      selected = if (length(choices) > 0) choices[[1L]] else ""
    )
    if (length(choices) > 0) {
      updateTextInput(session, "pdf_name", value = default_pdf_name(choices[[1L]]))
    }
    status_text("Refreshed report list.")
  })

  observeEvent(input$html_file, {
    updateTextInput(session, "pdf_name", value = default_pdf_name(input$html_file))
  }, ignoreInit = TRUE)

  observeEvent(input$generate, {
    req(input$html_file)
    html_file <- input$html_file
    if (!file.exists(html_file)) {
      status_text(paste0("Error: HTML file not found: ", html_file))
      return()
    }

    pdf_name <- trimws(input$pdf_name)
    if (!nzchar(pdf_name)) {
      pdf_name <- default_pdf_name(html_file)
    }
    if (!grepl("\\.pdf$", pdf_name, ignore.case = TRUE)) {
      pdf_name <- paste0(pdf_name, ".pdf")
    }

    tryCatch({
      render_pdf_from_html(html_file, pdf_name)
      status_text(paste0("Success: ", normalizePath(pdf_name, mustWork = FALSE)))
    }, error = function(e) {
      status_text(paste0("Error: ", conditionMessage(e)))
    })
  })

  observeEvent(input$render_pdf, {
    study_id <- trimws(input$study_id)
    if (!nzchar(study_id)) {
      render_status_text("Error: Study ID is required.")
      return()
    }

    report_type <- trimws(input$report_type)
    if (!report_type %in% c("DMC", "CSR")) {
      render_status_text("Error: Report Type must be DMC or CSR.")
      return()
    }

    include_domains <- trimws(input$include_domains)
    include_domains <- if (!nzchar(include_domains)) {
      NULL
    } else {
      trimws(strsplit(include_domains, ",", fixed = TRUE)[[1L]])
    }

    render_params <- default_render_params
    render_params$study_id <- study_id
    render_params$report_type <- report_type
    render_params$data_cutoff <- trimws(input$data_cutoff)
    render_params$include_domains <- include_domains
    render_params$conversion_strategy <- trimws(input$conversion_strategy)

    out_file <- make_output_name(study_id, report_type)
    pdf_file <- trimws(input$pdf_output_file)
    if (!nzchar(pdf_file)) {
      pdf_file <- sub("\\.html$", ".pdf", out_file, ignore.case = TRUE)
    } else if (!grepl("\\.pdf$", pdf_file, ignore.case = TRUE)) {
      pdf_file <- paste0(pdf_file, ".pdf")
    }

    render_status_text("Rendering HTML report (this may take several minutes)...")

    tryCatch({
      rmarkdown::render(
        input = "report.Rmd",
        params = render_params,
        output_file = out_file,
        output_dir = ".",
        envir = new.env(parent = globalenv()),
        quiet = FALSE
      )

      render_status_text("HTML complete. Generating PDF...")
      render_pdf_from_html(out_file, pdf_file)

      render_status_text(paste0(
        "Success:\nHTML: ", normalizePath(out_file, mustWork = FALSE),
        "\nPDF: ", normalizePath(pdf_file, mustWork = FALSE)
      ))
    }, error = function(e) {
      render_status_text(paste0("Error: ", conditionMessage(e)))
    })
  })

  output$status <- renderText(status_text())
  output$render_status <- renderText(render_status_text())
}

app <- shinyApp(ui = ui, server = server)

if (interactive()) {
  app
} else {
  shiny::runApp(app, launch.browser = TRUE)
}
