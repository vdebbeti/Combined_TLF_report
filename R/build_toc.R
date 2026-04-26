# R/build_toc.R - TOC data structure + sidebar/header HTML
# Packages: dplyr, glue
# Depends: R/utils.R

truncate_toc_text <- function(x, max_chars = NULL) {
  txt <- trimws(as.character(x))
  if (length(txt) == 0L || is.na(txt) || !nzchar(txt)) return("")
  if (is.null(max_chars) || is.na(max_chars)) return(txt)
  max_chars <- suppressWarnings(as.integer(max_chars))
  if (is.na(max_chars) || max_chars <= 0L) return(txt)
  if (nchar(txt, type = "width") <= max_chars) return(txt)
  paste0(substr(txt, 1L, max_chars - 1L), "...")
}

# Build a nested TOC list from manifest.
# Domain -> title_1 groups -> outputs(title_2).
build_toc_data <- function(manifest, toc_depth = 3L,
                           title1_max_chars = 60L,
                           title2_max_chars = 100L) {
  active <- manifest |>
    dplyr::arrange(domain, category, display_order) |>
    dplyr::mutate(include = toupper(as.character(include)) == "TRUE")

  domains <- unique(active$domain)

  lapply(domains, function(dom) {
    dom_df <- active |> dplyr::filter(domain == dom)
    dom_inc <- dom_df |> dplyr::filter(include)

    title1_vals <- unique(dom_df$title_1)

    list(
      domain = dom,
      label = domain_label(dom),
      color = domain_color(dom),
      count = nrow(dom_inc),
      anchor = make_anchor(paste0("domain-", dom)),
      groups = lapply(title1_vals, function(t1) {
        grp_df <- dom_df |> dplyr::filter(title_1 == t1)
        grp_anchor <- make_anchor(paste0("title1-", dom, "-", t1))

        list(
          title_1 = t1,
          title_1_short = truncate_toc_text(t1, title1_max_chars),
          anchor = grp_anchor,
          outputs = lapply(seq_len(nrow(grp_df)), function(i) {
            t2 <- grp_df$title_2[[i]]
            list(
              output_id = grp_df$output_id[[i]],
              title_2 = t2,
              title_2_short = truncate_toc_text(t2, title2_max_chars),
              anchor = make_anchor(grp_df$output_id[[i]]),
              include = isTRUE(grp_df$include[[i]]) || identical(grp_df$include[[i]], "TRUE")
            )
          })
        )
      })
    )
  })
}

render_toc_html <- function(toc_data, toc_depth = 3L) {
  dom_blocks <- vapply(toc_data, function(dom) {
    color <- dom$color
    count_badge <- glue::glue('<span class="toc-count">{dom$count}</span>')
    toggle <- '<button class="toc-domain-toggle" aria-label="collapse">&#9660;</button>'

    header <- glue::glue(
      '<div class="toc-domain-header" style="border-left:3px solid {color};">\n',
      '{toggle}\n',
      '<a href="#{dom$anchor}" class="toc-domain-link">{dom$label}</a>\n',
      '{count_badge}\n',
      '</div>\n'
    )

    body_inner <- ""
    if (toc_depth >= 2L) {
      group_blocks <- vapply(dom$groups, function(grp) {
        grp_link <- glue::glue(
          '<div class="toc-cat-item">\n',
          '<a href="#{grp$anchor}" class="toc-cat-link" title="{htmltools::htmlEscape(grp$title_1)}">{htmltools::htmlEscape(grp$title_1_short)}</a>\n'
        )

        out_links <- ""
        if (toc_depth >= 3L) {
          out_links <- paste(vapply(grp$outputs, function(out) {
            vis_cls <- if (out$include) "" else " toc-excluded"
            glue::glue(
              '<div class="toc-output-item{vis_cls}">\n',
              '<a href="#{out$anchor}" class="toc-output-link" title="{htmltools::htmlEscape(out$title_2)}">{out$output_id} - {htmltools::htmlEscape(out$title_2_short)}</a>\n',
              '</div>\n'
            )
          }, character(1L)), collapse = "")
        }

        paste0(grp_link, out_links, "</div>\n")
      }, character(1L))

      body_inner <- paste(group_blocks, collapse = "")
    }

    glue::glue(
      '<div class="toc-domain" data-domain="{dom$domain}">\n',
      '{header}',
      '<div class="toc-domain-body">\n{body_inner}</div>\n',
      '</div>\n'
    )
  }, character(1L))

  paste(dom_blocks, collapse = "\n")
}

render_document_toc_html <- function(toc_data) {
  dom_blocks <- vapply(toc_data, function(dom) {
    grp_blocks <- paste(vapply(dom$groups, function(grp) {
      out_items <- paste(vapply(grp$outputs, function(out) {
        glue::glue('<li><a href="#{out$anchor}">{htmltools::htmlEscape(out$title_2)}</a></li>')
      }, character(1L)), collapse = "\n")

      glue::glue(
        '<li>\n',
        '<a href="#{grp$anchor}" class="doc-toc-title1">{htmltools::htmlEscape(grp$title_1)}</a>\n',
        '<ul class="doc-toc-level2">\n',
        '{out_items}\n',
        '</ul>\n',
        '</li>\n'
      )
    }, character(1L)), collapse = "\n")

    glue::glue(
      '<section class="doc-toc-domain">\n',
      '<h3><a href="#{dom$anchor}">{htmltools::htmlEscape(dom$label)}</a></h3>\n',
      '<ul class="doc-toc-level1">\n',
      '{grp_blocks}\n',
      '</ul>\n',
      '</section>\n'
    )
  }, character(1L))

  glue::glue(
    '<section id="document-toc" class="document-toc">\n',
    '<h2 class="document-toc-title">Safety Report Table of Contents</h2>\n',
    '{paste(dom_blocks, collapse = "\n")}\n',
    '</section>\n\n'
  )
}

render_chrome_html <- function(params, toc_data, toc_depth = 3L) {
  report_badge_color <- if (identical(params$report_type, "CSR")) "#7C3AED" else "#DC2626"
  toc_html <- render_toc_html(toc_data, toc_depth)

  glue::glue(
    '<!-- fixed header -->\n',
    '<header id="top" class="fixed-header">\n',
    '<div class="header-inner">\n',
    '<span class="header-study-id">{htmltools::htmlEscape(params$study_id)}</span>\n',
    '<span class="header-sep">|</span>\n',
    '<span class="header-badge" style="background:{report_badge_color};">',
    '{htmltools::htmlEscape(params$report_type)}</span>\n',
    '<span class="header-sep">|</span>\n',
    '<span class="header-cutoff">Data Cutoff: {htmltools::htmlEscape(params$data_cutoff)}</span>\n',
    '</div>\n',
    '</header>\n\n',
    '<!-- sidebar TOC -->\n',
    '<nav id="sidebar-toc" class="sidebar-toc" aria-label="Table of Contents">\n',
    '<div class="toc-search-wrap">\n',
    '<input id="toc-search" type="search" placeholder="Search outputs..." ',
    'aria-label="Search table of contents" autocomplete="off" />\n',
    '<span class="toc-search-hint">Press / to focus</span>\n',
    '</div>\n',
    '<div class="toc-quick-links">\n',
    '<a href="#document-toc" class="toc-quick-link">TOC</a>\n',
    '</div>\n',
    '<div id="toc-tree">\n',
    '{toc_html}',
    '</div>\n',
    '</nav>\n\n',
    '<!-- main content wrapper -->\n',
    '<div id="main-content" class="main-content">\n'
  )
}

render_chrome_close_html <- function() {
  "</div><!-- /main-content -->\n"
}
