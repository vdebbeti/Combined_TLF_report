# R/convert_rtf.R - output-to-PNG conversion with caching
# Supports: RTF, PDF, image formats, and HTML (via webshot2)
# Packages: magick, fs, tools, processx
# Depends: R/utils.R (source before using)

# ---------------------------------------------------------------------------
# Quality check
# ---------------------------------------------------------------------------

check_png_quality <- function(png_path, source_path = NULL) {
  tryCatch({
    img <- magick::image_read(png_path)
    info <- magick::image_info(img)
    gray_mean <- mean(as.integer(magick::image_data(img, "gray")))
    checks <- list(
      width_ok = info$width >= 800,
      height_ok = info$height >= 200,
      not_blank = gray_mean < 250,
      filesize_ok = file.size(png_path) > 5000
    )
    checks$all_pass <- all(unlist(checks))
    checks
  }, error = function(e) {
    list(
      width_ok = FALSE,
      height_ok = FALSE,
      not_blank = FALSE,
      filesize_ok = FALSE,
      all_pass = FALSE,
      error = conditionMessage(e)
    )
  })
}

# ---------------------------------------------------------------------------
# Cache helpers
# ---------------------------------------------------------------------------

cache_key <- function(file_path, dpi, method) {
  if (!file.exists(file_path)) {
    return(paste0(
      "missing_",
      gsub("[^a-z0-9]", "_", tolower(basename(file_path))),
      "_", dpi, "_", method
    ))
  }
  md5 <- unname(tools::md5sum(file_path))
  paste0(md5, "_", dpi, "_", method)
}

get_cached_png <- function(cache_dir, key) {
  path <- file.path(cache_dir, paste0(key, ".png"))
  if (file.exists(path)) path else NULL
}

save_to_cache <- function(src_png, cache_dir, key) {
  fs::dir_create(cache_dir, recurse = TRUE)
  dest <- file.path(cache_dir, paste0(key, ".png"))
  fs::file_copy(src_png, dest, overwrite = TRUE)
  dest
}

normalize_output_ext <- function(path) {
  tolower(tools::file_ext(path))
}

# ---------------------------------------------------------------------------
# RTF conversion: primary path (magick)
# ---------------------------------------------------------------------------

convert_rtf_magick_impl <- function(rtf_path, dpi) {
  tryCatch({
    img <- magick::image_read(rtf_path, density = dpi)
    if (length(img) > 1) {
      img <- magick::image_append(img, stack = TRUE)
    }
    img <- magick::image_convert(img, "png")
    img <- magick::image_background(img, "white", flatten = TRUE)
    tmp <- tempfile(fileext = ".png")
    magick::image_write(img, tmp, format = "png")
    list(success = TRUE, tmp_path = tmp, warnings = character(0))
  }, error = function(e) {
    list(success = FALSE, tmp_path = NA_character_, warnings = conditionMessage(e))
  })
}

# ---------------------------------------------------------------------------
# RTF fallback path: LibreOffice headless
# ---------------------------------------------------------------------------

convert_rtf_lo <- function(rtf_path, dpi) {
  lo <- tryCatch(require_libreoffice(), error = function(e) {
    list(found = FALSE, path = NA, version = NA, err = conditionMessage(e))
  })

  if (!isTRUE(lo$found)) {
    msg <- if (!is.null(lo$err)) lo$err else "LibreOffice not found"
    return(list(
      success = FALSE,
      tmp_path = NA_character_,
      method = "libreoffice",
      warnings = msg
    ))
  }

  tmp_dir <- tempfile()
  dir.create(tmp_dir, recursive = TRUE)
  on.exit(unlink(tmp_dir, recursive = TRUE), add = TRUE)

  tmp_rtf <- file.path(tmp_dir, basename(rtf_path))
  file.copy(rtf_path, tmp_rtf)

  lo_result <- tryCatch(
    processx::run(
      lo$path,
      args = c(
        "--headless", "--norestore", "--nofirststartwizard",
        "--convert-to", "pdf", "--outdir", tmp_dir, tmp_rtf
      ),
      timeout = 120L,
      error_on_status = FALSE,
      windows_hide_window = TRUE
    ),
    error = function(e) list(status = 1L, stderr = conditionMessage(e), stdout = "")
  )

  if (lo_result$status != 0L) {
    return(list(
      success = FALSE,
      tmp_path = NA_character_,
      method = "libreoffice",
      warnings = paste0("LO conversion failed: ", trimws(lo_result$stderr))
    ))
  }

  pdf_name <- sub("\\.rtf$", ".pdf", basename(rtf_path), ignore.case = TRUE)
  pdf_path <- file.path(tmp_dir, pdf_name)
  if (!file.exists(pdf_path)) {
    pdfs <- list.files(tmp_dir, pattern = "\\.pdf$", full.names = TRUE)
    if (length(pdfs) == 0L) {
      return(list(
        success = FALSE,
        tmp_path = NA_character_,
        method = "libreoffice",
        warnings = "LO did not produce a PDF output file"
      ))
    }
    pdf_path <- pdfs[[1L]]
  }

  convert_pdf_to_png(pdf_path, dpi, method_name = "libreoffice")
}

# ---------------------------------------------------------------------------
# Generic converters
# ---------------------------------------------------------------------------

convert_image_to_png <- function(image_path) {
  tryCatch({
    img <- magick::image_read(image_path)
    if (length(img) > 1L) {
      img <- img[[1L]]
    }
    img <- magick::image_convert(img, "png")
    img <- magick::image_background(img, "white", flatten = TRUE)
    tmp_png <- tempfile(fileext = ".png")
    magick::image_write(img, tmp_png, format = "png")
    list(success = TRUE, tmp_path = tmp_png, method = "image", warnings = character(0))
  }, error = function(e) {
    list(success = FALSE, tmp_path = NA_character_, method = "image", warnings = conditionMessage(e))
  })
}

convert_pdf_to_png <- function(pdf_path, dpi, method_name = "pdf") {
  tryCatch({
    if (requireNamespace("pdftools", quietly = TRUE)) {
      tmp_dir <- tempfile()
      dir.create(tmp_dir, recursive = TRUE)
      on.exit(unlink(tmp_dir, recursive = TRUE), add = TRUE)

      pages <- pdftools::pdf_convert(
        pdf = pdf_path,
        format = "png",
        dpi = dpi,
        filenames = file.path(tmp_dir, "page-%03d.png"),
        verbose = FALSE
      )
      pages <- pages[file.exists(pages)]
      if (length(pages) == 0L) stop("pdftools produced no PNG pages")

      if (length(pages) == 1L) {
        tmp_png <- tempfile(fileext = ".png")
        file.copy(pages[[1L]], tmp_png, overwrite = TRUE)
      } else {
        imgs <- magick::image_read(pages)
        imgs <- magick::image_append(imgs, stack = TRUE)
        imgs <- magick::image_background(imgs, "white", flatten = TRUE)
        tmp_png <- tempfile(fileext = ".png")
        magick::image_write(imgs, tmp_png, format = "png")
      }

      return(list(success = TRUE, tmp_path = tmp_png, method = method_name, warnings = character(0)))
    }

    img <- magick::image_read(pdf_path, density = dpi)
    if (length(img) > 1L) {
      img <- magick::image_append(img, stack = TRUE)
    }
    img <- magick::image_convert(img, "png")
    img <- magick::image_background(img, "white", flatten = TRUE)
    tmp_png <- tempfile(fileext = ".png")
    magick::image_write(img, tmp_png, format = "png")
    list(success = TRUE, tmp_path = tmp_png, method = method_name, warnings = character(0))
  }, error = function(e) {
    list(success = FALSE, tmp_path = NA_character_, method = method_name, warnings = conditionMessage(e))
  })
}

convert_html_to_png <- function(html_path) {
  if (requireNamespace("webshot2", quietly = TRUE)) {
    return(tryCatch({
      file_url <- paste0("file:///", gsub("\\\\", "/", normalizePath(html_path, mustWork = TRUE)))
      tmp_png <- tempfile(fileext = ".png")
      webshot2::webshot(
        url = file_url,
        file = tmp_png,
        vwidth = 1400,
        vheight = 2200
      )
      list(success = TRUE, tmp_path = tmp_png, method = "html", warnings = character(0))
    }, error = function(e) {
      list(success = FALSE, tmp_path = NA_character_, method = "html", warnings = conditionMessage(e))
    }))
  }

  # Fallback: render HTML to PDF using pagedown, then PDF to PNG.
  if (requireNamespace("pagedown", quietly = TRUE)) {
    return(tryCatch({
      html_abs <- normalizePath(html_path, mustWork = TRUE)
      tmp_pdf <- tempfile(fileext = ".pdf")
      pagedown::chrome_print(input = html_abs, output = tmp_pdf)
      pdf_res <- convert_pdf_to_png(tmp_pdf, dpi = 150L, method_name = "html")
      if (isTRUE(pdf_res$success)) {
        return(pdf_res)
      }
      list(
        success = FALSE,
        tmp_path = NA_character_,
        method = "html",
        warnings = paste0("HTML->PDF fallback failed: ", pdf_res$warnings)
      )
    }, error = function(e) {
      list(success = FALSE, tmp_path = NA_character_, method = "html", warnings = conditionMessage(e))
    }))
  }

  # Final fallback with no extra packages: return a generated placeholder image.
  tryCatch({
    msg <- paste(
      "[HTML Preview Placeholder]",
      "Install 'webshot2' or 'pagedown' to render full HTML content.",
      paste0("File: ", basename(html_path)),
      sep = "\n\n"
    )
    img <- magick::image_blank(1400, 900, color = "white")
    img <- magick::image_annotate(
      img, msg,
      gravity = "northwest", location = "+40+40",
      size = 32, color = "#1f2937", font = "sans"
    )
    img <- magick::image_border(img, "#cbd5e0", "2x2")
    tmp_png <- tempfile(fileext = ".png")
    magick::image_write(img, tmp_png, format = "png")
    list(
      success = TRUE,
      tmp_path = tmp_png,
      method = "html-placeholder",
      warnings = "HTML rendered as placeholder image (install webshot2 or pagedown for full capture)."
    )
  }, error = function(e) {
    list(
      success = FALSE,
      tmp_path = NA_character_,
      method = "html",
      warnings = paste0(
        "HTML conversion failed and placeholder generation failed: ",
        conditionMessage(e)
      )
    )
  })
}

finalize_cached_result <- function(src_path,
                                   cache_dir,
                                   key,
                                   method,
                                   warnings = character(0),
                                   quality_check_pass = NA) {
  dest <- save_to_cache(src_path, cache_dir, key)
  file.remove(src_path)
  list(
    success = TRUE,
    png_path = dest,
    method = method,
    warnings = warnings,
    quality_check_pass = quality_check_pass,
    from_cache = FALSE
  )
}

cached_or_convert <- function(file_path,
                              cache_dir,
                              dpi,
                              method,
                              converter,
                              apply_quality_check = FALSE) {
  key <- cache_key(file_path, dpi, method)
  cached <- get_cached_png(cache_dir, key)
  if (!is.null(cached)) {
    return(list(
      success = TRUE,
      png_path = cached,
      method = method,
      warnings = character(0),
      quality_check_pass = if (apply_quality_check) TRUE else NA,
      from_cache = TRUE
    ))
  }

  res <- converter()
  if (!res$success) {
    return(list(
      success = FALSE,
      png_path = NA_character_,
      method = method,
      warnings = res$warnings,
      quality_check_pass = FALSE
    ))
  }

  if (isTRUE(apply_quality_check)) {
    qc <- check_png_quality(res$tmp_path, file_path)
    if (!isTRUE(qc$all_pass)) {
      failed_checks <- names(Filter(isFALSE, qc[names(qc) != "all_pass"]))
      wmsg <- paste0(
        "Quality check failed (",
        paste(failed_checks, collapse = ", "),
        "): ",
        basename(file_path)
      )
      file.remove(res$tmp_path)
      return(list(
        success = FALSE,
        png_path = NA_character_,
        method = method,
        warnings = wmsg,
        quality_check_pass = FALSE
      ))
    }
    return(finalize_cached_result(res$tmp_path, cache_dir, key, method, quality_check_pass = TRUE))
  }

  finalize_cached_result(res$tmp_path, cache_dir, key, method, quality_check_pass = NA)
}

# ---------------------------------------------------------------------------
# Main entry: RTF path (backward compatible)
# ---------------------------------------------------------------------------

convert_rtf <- function(rtf_path,
                        cache_dir = "./cache",
                        dpi = 150L,
                        strategy = "auto") {
  fs::dir_create(cache_dir, recurse = TRUE)

  if (!file.exists(rtf_path)) {
    return(list(
      success = FALSE,
      png_path = NA_character_,
      method = "placeholder",
      warnings = paste0("File not found: ", rtf_path),
      quality_check_pass = NA
    ))
  }

  try_magick <- function() {
    cached_or_convert(
      file_path = rtf_path,
      cache_dir = cache_dir,
      dpi = dpi,
      method = "magick",
      converter = function() convert_rtf_magick_impl(rtf_path, dpi),
      apply_quality_check = TRUE
    )
  }

  try_lo <- function() {
    cached_or_convert(
      file_path = rtf_path,
      cache_dir = cache_dir,
      dpi = dpi,
      method = "libreoffice",
      converter = function() convert_rtf_lo(rtf_path, dpi),
      apply_quality_check = FALSE
    )
  }

  switch(
    strategy,
    magick_only = {
      r <- try_magick()
      if (r$success) r else list(
        success = FALSE,
        png_path = NA_character_,
        method = "placeholder",
        warnings = r$warnings,
        quality_check_pass = FALSE
      )
    },
    lo_only = try_lo(),
    lo_preferred = {
      lo_info <- detect_libreoffice()
      if (isTRUE(lo_info$found)) try_lo() else try_magick()
    },
    auto = {
      r <- try_magick()
      if (r$success) {
        r
      } else {
        message("INFO [convert]: magick failed for ", basename(rtf_path), " - trying LibreOffice fallback")
        r2 <- try_lo()
        if (r2$success) {
          r2
        } else {
          list(
            success = FALSE,
            png_path = NA_character_,
            method = "placeholder",
            warnings = paste0("magick: ", r$warnings, "; lo: ", r2$warnings),
            quality_check_pass = FALSE
          )
        }
      }
    },
    stop("Unknown conversion_strategy: '", strategy,
         "'. Use 'auto', 'magick_only', 'lo_only', or 'lo_preferred'.")
  )
}

# ---------------------------------------------------------------------------
# Main entry: generic output file (RTF + R-generated outputs)
# ---------------------------------------------------------------------------

convert_output_file <- function(file_path,
                                cache_dir = "./cache",
                                dpi = 150L,
                                strategy = "auto") {
  fs::dir_create(cache_dir, recurse = TRUE)

  if (!file.exists(file_path)) {
    return(list(
      success = FALSE,
      png_path = NA_character_,
      method = "placeholder",
      warnings = paste0("File not found: ", file_path),
      quality_check_pass = NA
    ))
  }

  ext <- normalize_output_ext(file_path)
  image_exts <- c("png", "jpg", "jpeg", "bmp", "gif", "tif", "tiff", "webp")

  if (identical(ext, "rtf")) {
    return(convert_rtf(file_path, cache_dir = cache_dir, dpi = dpi, strategy = strategy))
  }

  if (ext %in% image_exts) {
    return(cached_or_convert(
      file_path = file_path,
      cache_dir = cache_dir,
      dpi = dpi,
      method = "image",
      converter = function() convert_image_to_png(file_path),
      apply_quality_check = FALSE
    ))
  }

  if (identical(ext, "pdf")) {
    return(cached_or_convert(
      file_path = file_path,
      cache_dir = cache_dir,
      dpi = dpi,
      method = "pdf",
      converter = function() convert_pdf_to_png(file_path, dpi, method_name = "pdf"),
      apply_quality_check = FALSE
    ))
  }

  if (ext %in% c("html", "htm")) {
    return(cached_or_convert(
      file_path = file_path,
      cache_dir = cache_dir,
      dpi = dpi,
      method = "html",
      converter = function() convert_html_to_png(file_path),
      apply_quality_check = FALSE
    ))
  }

  list(
    success = FALSE,
    png_path = NA_character_,
    method = "placeholder",
    warnings = paste0(
      "Unsupported file extension '.", ext,
      "' for file: ", basename(file_path),
      ". Supported: .rtf, .pdf, .png, .jpg, .jpeg, .bmp, .gif, .tif, .tiff, .webp, .html, .htm"
    ),
    quality_check_pass = NA
  )
}
