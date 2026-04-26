# R/utils.R — shared helpers
# Packages: glue, processx

domain_colors <- function() {
  c(
    AE = "#DC2626",
    LB = "#2563EB",
    VS = "#0D9488",
    EG = "#7C3AED",
    CM = "#D97706",
    MH = "#6B7280",
    EX = "#16A34A",
    TU = "#F97316",
    DS = "#EC4899"
  )
}

domain_color <- function(domain) {
  palette <- domain_colors()
  col <- palette[domain]
  if (is.na(col)) "#6B7280" else unname(col)
}

domain_label <- function(domain) {
  labels <- c(
    AE = "Adverse Events",
    LB = "Laboratory",
    VS = "Vital Signs",
    EG = "ECG / Cardiac",
    CM = "Concomitant Medications",
    MH = "Medical History",
    EX = "Exposure",
    TU = "Tumor",
    DS = "Disposition"
  )
  lbl <- labels[domain]
  if (is.na(lbl)) domain else unname(lbl)
}

badge_html <- function(text, bg = "#6B7280", fg = "#ffffff", cls = "badge") {
  glue::glue(
    '<span class="{cls}" style="background:{bg};color:{fg};">{text}</span>'
  )
}

make_anchor <- function(x) {
  gsub("[^a-zA-Z0-9_-]", "-", tolower(trimws(x)))
}

# Detect LibreOffice binary in priority order
detect_libreoffice <- function() {
  candidates <- c(
    Sys.getenv("LIBREOFFICE_PATH"),
    unname(Sys.which("soffice")),
    "/usr/lib/libreoffice/program/soffice",
    "/Applications/LibreOffice.app/Contents/MacOS/soffice",
    "C:/Program Files/LibreOffice/program/soffice.exe"
  )
  candidates <- candidates[nchar(trimws(candidates)) > 0]

  for (path in candidates) {
    if (file.exists(path)) {
      version <- tryCatch({
        r <- processx::run(path, args = "--version", timeout = 10L,
                           error_on_status = FALSE,
                           windows_hide_window = TRUE)
        trimws(r$stdout)
      }, error = function(e) "unknown")
      return(list(
        found   = TRUE,
        path    = normalizePath(path, winslash = "/"),
        version = version
      ))
    }
  }

  list(found = FALSE, path = NA_character_, version = NA_character_)
}

require_libreoffice <- function() {
  lo <- detect_libreoffice()
  if (!lo$found) {
    stop(paste0(
      "LibreOffice not found. Install from https://www.libreoffice.org/download/\n",
      "or set LIBREOFFICE_PATH in your .Renviron to the soffice binary path.\n",
      "Alternatively, set conversion_strategy='magick_only' to use officer+magick only."
    ))
  }
  lo
}

# Detect Ghostscript binary in priority order.
# On Windows, ImageMagick may call "gs" even when only gswin64c.exe is present.
detect_ghostscript <- function() {
  sys_gs <- unname(Sys.which("gs"))
  sys_gs64 <- unname(Sys.which("gswin64c"))
  sys_gs32 <- unname(Sys.which("gswin32c"))

  candidates <- c(
    Sys.getenv("GHOSTSCRIPT_PATH"),
    Sys.getenv("R_GSCMD"),
    sys_gs,
    sys_gs64,
    sys_gs32,
    "C:/Program Files/gs/gs10.05.1/bin/gswin64c.exe",
    "C:/Program Files/gs/gs10.04.0/bin/gswin64c.exe",
    "C:/Program Files/gs/gs10.03.1/bin/gswin64c.exe",
    "C:/Program Files/gs/gs10.02.1/bin/gswin64c.exe",
    "C:/Program Files/gs/gs10.01.2/bin/gswin64c.exe",
    "C:/Program Files/gs/gs10.00.0/bin/gswin64c.exe",
    "/usr/bin/gs",
    "/usr/local/bin/gs",
    "/opt/homebrew/bin/gs"
  )
  candidates <- unique(candidates[nchar(trimws(candidates)) > 0])

  version_for <- function(path) {
    out <- tryCatch(
      processx::run(
        path,
        args = c("--version"),
        timeout = 10L,
        error_on_status = FALSE,
        windows_hide_window = TRUE
      ),
      error = function(e) NULL
    )
    if (!is.null(out) && nzchar(trimws(out$stdout))) {
      return(trimws(out$stdout))
    }
    out2 <- tryCatch(
      processx::run(
        path,
        args = c("-version"),
        timeout = 10L,
        error_on_status = FALSE,
        windows_hide_window = TRUE
      ),
      error = function(e) NULL
    )
    if (!is.null(out2) && nzchar(trimws(out2$stdout))) {
      return(trimws(out2$stdout))
    }
    "unknown"
  }

  for (path in candidates) {
    if (file.exists(path)) {
      norm <- normalizePath(path, winslash = "/", mustWork = FALSE)
      cmd <- tolower(tools::file_path_sans_ext(basename(norm)))
      return(list(
        found = TRUE,
        path = norm,
        command = cmd,
        version = version_for(norm),
        shim_used = FALSE,
        shim_path = NA_character_
      ))
    }
  }

  list(
    found = FALSE,
    path = NA_character_,
    command = NA_character_,
    version = NA_character_,
    shim_used = FALSE,
    shim_path = NA_character_
  )
}

# Configure Ghostscript so ImageMagick delegates can find it reliably.
configure_ghostscript_for_magick <- function() {
  gs <- detect_ghostscript()
  if (!isTRUE(gs$found)) return(gs)

  # Hint both R and ImageMagick delegates.
  Sys.setenv(R_GSCMD = gs$path)
  Sys.setenv(MAGICK_GHOSTSCRIPT_PATH = gs$path)
  gs_dir <- dirname(gs$path)
  old_path <- Sys.getenv("PATH")
  if (!gs_dir %in% strsplit(old_path, .Platform$path.sep, fixed = TRUE)[[1L]]) {
    Sys.setenv(PATH = paste(gs_dir, old_path, sep = .Platform$path.sep))
  }

  # Some Windows builds call "gs". If only gswin64c/gswin32c exists,
  # create a temporary shim named gs.exe (preferred) and prepend it to PATH.
  if (.Platform$OS.type == "windows" &&
      identical(unname(Sys.which("gs")), "") &&
      gs$command %in% c("gswin64c", "gswin32c")) {
    shim_dir <- file.path(tempdir(), "gs-shim")
    dir.create(shim_dir, recursive = TRUE, showWarnings = FALSE)
    shim_exe <- file.path(shim_dir, "gs.exe")
    copy_ok <- tryCatch(
      file.copy(gs$path, shim_exe, overwrite = TRUE),
      error = function(e) FALSE
    )
    shim_path <- shim_exe
    if (!isTRUE(copy_ok)) {
      # Fallback if copying executable fails.
      shim_path <- file.path(shim_dir, "gs.bat")
      lines <- c(
        "@echo off",
        paste0("\"", gsub("/", "\\\\", gs$path), "\" %*")
      )
      writeLines(lines, shim_path, useBytes = TRUE)
    }
    Sys.setenv(PATH = paste(shim_dir, Sys.getenv("PATH"), sep = .Platform$path.sep))
    gs$shim_used <- TRUE
    gs$shim_path <- normalizePath(shim_path, winslash = "/", mustWork = FALSE)
  }

  gs
}

# Validate manifest on load; warn on issues but do not stop
validate_manifest <- function(manifest, outputs_dir) {
  required_cols <- c("output_id", "domain", "category", "title",
                     "filename", "output_type", "display_order",
                     "description", "include")
  missing_cols <- setdiff(required_cols, names(manifest))
  if (length(missing_cols) > 0) {
    stop("Manifest is missing required columns: ", paste(missing_cols, collapse = ", "))
  }

  # Check for missing files
  included <- manifest[toupper(as.character(manifest$include)) == "TRUE", ]
  for (i in seq_len(nrow(included))) {
    fpath <- file.path(outputs_dir, included$filename[i])
    if (!file.exists(fpath)) {
      message("WARN [manifest]: File not found — ", included$filename[i],
              " (output_id: ", included$output_id[i], ")")
    }
  }

  # Warn on duplicate display_order within domain+category
  dupes <- manifest |>
    dplyr::group_by(domain, category, display_order) |>
    dplyr::filter(dplyr::n() > 1) |>
    dplyr::ungroup()
  if (nrow(dupes) > 0) {
    message("WARN [manifest]: Duplicate display_order within domain+category for: ",
            paste(dupes$output_id, collapse = ", "))
  }

  invisible(manifest)
}
