# R/render_section.R - HTML section renderers for main content
# Packages: glue, htmltools
# Depends: R/utils.R, R/convert_rtf.R

render_title_page <- function(params, render_ts) {
  report_label <- if (identical(params$report_type, "CSR")) {
    "Clinical Study Report"
  } else {
    "Data Monitoring Committee Packet"
  }

  glue::glue(
    '<section id="title-page" class="title-page">\n',
    '<div class="title-page-inner">\n',
    '<div class="title-page-logo">&#9679; CONFIDENTIAL</div>\n',
    '<h1 class="title-page-studyid">{htmltools::htmlEscape(params$study_id)}</h1>\n',
    '<div class="title-page-report-type">{htmltools::htmlEscape(report_label)}</div>\n',
    '<h2 class="title-page-protocol">{htmltools::htmlEscape(params$protocol_title)}</h2>\n',
    '<table class="title-meta-table">\n',
    '<tr><th>Sponsor</th><td>{htmltools::htmlEscape(params$sponsor)}</td></tr>\n',
    '<tr><th>Data Cutoff</th><td>{htmltools::htmlEscape(params$data_cutoff)}</td></tr>\n',
    '<tr><th>Report Type</th><td>{htmltools::htmlEscape(params$report_type)}</td></tr>\n',
    '<tr><th>Rendered</th><td>{render_ts}</td></tr>\n',
    '</table>\n',
    '</div>\n',
    '</section>\n\n'
  )
}

render_domain_separator <- function(domain, n_included, n_total) {
  color <- domain_color(domain)
  label <- domain_label(domain)
  anchor <- make_anchor(paste0("domain-", domain))

  glue::glue(
    '<div id="{anchor}" class="domain-separator" ',
    'style="border-left:6px solid {color};background:linear-gradient(135deg,{color}18,{color}05);">\n',
    '<span class="domain-sep-name" style="color:{color};">{label}</span>\n',
    '<span class="domain-sep-domain-code">{domain}</span>\n',
    '<span class="domain-sep-count">{n_included} of {n_total} output(s) included</span>\n',
    '</div>\n\n'
  )
}

render_title1_anchor <- function(domain, title_1) {
  anchor <- make_anchor(paste0("title1-", domain, "-", title_1))
  glue::glue(
    '<div id="{anchor}" class="category-anchor">\n',
    '<span class="category-label">{htmltools::htmlEscape(title_1)}</span>\n',
    '</div>\n\n'
  )
}

render_error_placeholder <- function(output_id, filename, error_msg) {
  glue::glue(
    '<div class="error-placeholder">\n',
    '<div class="error-placeholder-header">&#9888; Conversion Failed</div>\n',
    '<dl class="error-details">\n',
    '<dt>Output ID</dt><dd>{htmltools::htmlEscape(output_id)}</dd>\n',
    '<dt>File</dt><dd><code>{htmltools::htmlEscape(filename)}</code></dd>\n',
    '<dt>Error</dt><dd>{htmltools::htmlEscape(as.character(error_msg))}</dd>\n',
    '</dl>\n',
    '</div>\n'
  )
}

render_output_section <- function(row,
                                  outputs_dir,
                                  cache_dir,
                                  conversion_strategy,
                                  render_log_env) {
  output_id    <- row$output_id
  domain       <- row$domain
  title_1      <- row$title_1
  title_2      <- row$title_2
  filename     <- row$filename
  output_type  <- row$output_type
  description  <- if (!is.na(row$description)) trimws(row$description) else ""
  include_flag <- isTRUE(row$include) || identical(row$include, "TRUE")
  anchor       <- make_anchor(output_id)
  color        <- domain_color(domain)
  dpi          <- if (identical(output_type, "figure")) 200L else 150L

  section_open <- glue::glue(
    '<section id="{anchor}" class="output-section" data-domain="{domain}">\n',
    '<h2 class="output-title1-heading">{htmltools::htmlEscape(title_1)}</h2>\n',
    '<h3 class="output-title2-heading">{htmltools::htmlEscape(title_2)}</h3>\n',
    '<div class="output-header" style="border-left:4px solid {color};">\n',
    '<span class="output-id-badge">{htmltools::htmlEscape(output_id)}</span>\n',
    '<span class="output-title">{htmltools::htmlEscape(title_2)}</span>\n',
    '<a href="#document-toc" class="section-jump-link" aria-label="Jump to table of contents">TOC</a>\n',
    '</div>\n'
  )

  log_row <- data.frame(
    output_id          = output_id,
    filename           = filename,
    include            = include_flag,
    conversion_method  = "placeholder",
    quality_check_pass = NA,
    stringsAsFactors   = FALSE
  )

  if (!include_flag) {
    cat(section_open)
    cat(glue::glue(
      '<div class="not-included">\n',
      '<span class="badge badge-muted">Not included in this report</span>\n',
      '</div>\n',
      '</section>\n\n'
    ))
    render_log_env$log <- rbind(render_log_env$log, log_row)
    return(invisible(NULL))
  }

  desc_html <- if (nchar(description) > 0L) {
    paste0('<p class="output-description">', htmltools::htmlEscape(description), '</p>\n')
  } else {
    ""
  }

  rtf_path <- file.path(outputs_dir, filename)

  result <- convert_output_file(
    file_path = rtf_path,
    cache_dir = cache_dir,
    dpi       = dpi,
    strategy  = conversion_strategy
  )

  log_row$conversion_method  <- result$method
  log_row$quality_check_pass <- if (is.null(result$quality_check_pass)) {
    NA
  } else {
    as.logical(result$quality_check_pass)[1]
  }
  render_log_env$log <- rbind(render_log_env$log, log_row)

  cat(section_open)
  cat(desc_html)

  if (!result$success) {
    err_msg <- paste(result$warnings, collapse = "; ")
    cat(render_error_placeholder(output_id, filename, err_msg))
  } else {
    rel_path <- gsub("\\\\", "/", result$png_path)
    type_cls <- if (identical(output_type, "figure")) "output-figure" else "output-table"
    cat(glue::glue(
      '<figure class="output-figure-wrap {type_cls}">\n',
      '<img src="{rel_path}" ',
      'alt="{htmltools::htmlEscape(title_2)}" ',
      'class="output-image" loading="eager" />\n',
      '</figure>\n'
    ))
  }

  cat('</section>\n\n')
  invisible(NULL)
}
