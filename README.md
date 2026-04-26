# Clinical Trial Safety Report Bundler

A parameterized R Markdown system that ingests safety outputs (SAS RTF and R-generated files such as PDF/PNG/HTML), converts them to images, and bundles them into a single navigable HTML file for internal medical review (DMC packets ~50 outputs, CSR packages ~400 outputs).

---

## Setup

### 1. Install R packages

```r
install.packages(c(
  "rmarkdown", "knitr", "officer", "magick",
  "dplyr", "purrr", "readr", "htmltools",
  "glue", "fs", "processx", "pdftools", "webshot2",
  "pagedown", "shiny"
))
```

If you cannot write to the system R library (common on locked-down Windows setups), create a project-local library and install there:
```r
dir.create(".Rlibs", showWarnings = FALSE, recursive = TRUE)
install.packages(c("pagedown", "rmarkdown"), lib = ".Rlibs")
```

`render.R` and `pdf_export_app.R` automatically add `./.Rlibs` to `.libPaths()` when present.

### 2. Install ImageMagick

| OS      | Command |
|---------|---------|
| Windows | Download from https://imagemagick.org/script/download.php (check "Install legacy utilities") |
| macOS   | `brew install imagemagick` |
| Linux   | `sudo apt install imagemagick` |

After installing, restart R and verify:
```r
magick::image_read("logo:")  # should return the ImageMagick logo
```

### 3. Install Ghostscript (required)

Ghostscript is required by ImageMagick delegates when converting RTF/PDF content.

| OS      | Command |
|---------|---------|
| Windows | Download from https://ghostscript.com/releases/gsdnld.html |
| macOS   | `brew install ghostscript` |
| Linux   | `sudo apt install ghostscript` |

After installing, restart R. Optional in `.Renviron` if you use a custom location:
```
GHOSTSCRIPT_PATH=/custom/path/to/ghostscript/executable
```

### 4. (Optional) Install LibreOffice

Required only when `conversion_strategy` is `"lo_only"` or `"lo_preferred"`, or when the ImageMagick path fails quality checks in `"auto"` mode.

| OS      | Command |
|---------|---------|
| Windows | `winget install TheDocumentFoundation.LibreOffice` |
| macOS   | `brew install --cask libreoffice` |
| Linux   | `sudo apt install libreoffice` |

To point to a non-standard installation path, add to your `.Renviron`:
```
LIBREOFFICE_PATH=/custom/path/to/soffice
```

---

## Populate the manifest

1. Copy `manifest_template.csv` to `manifest.csv` (or edit `manifest.csv` directly).
2. Add one row per output. Required columns:

| Column | Description |
|--------|-------------|
| `output_id` | Unique ID, e.g. `T14-3-1-1` |
| `domain` | CDISC domain code: `AE`, `LB`, `VS`, `EG`, `CM`, `MH`, `EX`, `TU`, `DS` |
| `category` | Sub-grouping within domain, e.g. `Summary`, `Severity` |
| `title_1` | Optional TOC/heading level 1 label for this output (falls back to `category`) |
| `title_2` | Optional TOC/heading level 2 label for this output (falls back to `title`) |
| `title` | Human-readable title shown in TOC and section header |
| `filename` | Output filename relative to `outputs_dir`, e.g. `t_ae_summary.rtf`, `plot_ae_rate.pdf`, `figure1.png` |
| `output_type` | `"table"` (150 DPI) or `"figure"` (200 DPI) |
| `display_order` | Integer sort key — unique within each `domain`+`category` |
| `description` | One-sentence context shown before the output (may be empty) |
| `include` | `TRUE` to render; `FALSE` for "Not included" placeholder |

3. Place output files in `outputs/rtf/` (or the path set in `outputs_dir`).
4. Supported file formats: `.rtf`, `.pdf`, `.png`, `.jpg`, `.jpeg`, `.bmp`, `.gif`, `.tif`, `.tiff`, `.webp`, `.html`, `.htm`.
5. For `.html` manifest inputs, install either `webshot2` or `pagedown` (at least one is required).

---

## How to run

### Interactive (RStudio or R console)

```r
setwd("path/to/safety-report")
source("render.R")
```

Or use the **Knit with Parameters** button in RStudio on `report.Rmd`.

### Command line / SAS batch / CI pipeline

```bash
Rscript render.R --study_id="STUDY-002" --report_type="CSR" --data_cutoff="2026-03-31"
```

Generate HTML + PDF:
```bash
Rscript render.R --study_id="STUDY-002" --report_type="CSR" --generate_pdf=true
```

Standalone click UI (separate from report HTML) to render report + PDF or export an existing HTML report to PDF:
```r
setwd("path/to/safety-report")
shiny::runApp("pdf_export_app.R")
```

Windows double-click launcher:
```bat
launch_pdf_export_app.bat
```

Available overrides:

| Argument | Default | Description |
|----------|---------|-------------|
| `--study_id` | `STUDY-001` | Study identifier |
| `--protocol_title` | ... | Full protocol title |
| `--sponsor` | ... | Sponsor name |
| `--data_cutoff` | `2025-10-01` | Data cutoff date |
| `--report_type` | `DMC` | `DMC` or `CSR` |
| `--outputs_dir` | `./outputs/rtf/` | RTF files directory |
| `--manifest_file` | `./manifest.csv` | Manifest path |
| `--toc_depth` | `3` | `1`=domain only, `2`=+category, `3`=+output |
| `--toc_title1_max_chars` | `60` | Sidebar TOC max characters for level-1 labels (`title_1`) |
| `--toc_title2_max_chars` | `100` | Sidebar TOC max characters for level-2 labels (`title_2`) |
| `--include_domains` | (all) | Comma-separated domain filter, e.g. `AE,LB,VS` |
| `--conversion_strategy` | `auto` | See below |
| `--generate_pdf` | `FALSE` | Also generate PDF from rendered HTML (`TRUE`/`FALSE`) |
| `--pdf_output_file` | auto from HTML name | Optional explicit PDF output filename |

The output HTML is written to the working directory as `{study_id}_{report_type}_safety_report_{YYYYMMDD}.html`.
If `--generate_pdf=TRUE`, a PDF with the same basename is generated (unless overridden by `--pdf_output_file`).

### PDF export behavior

- PDF export uses `pagedown::chrome_print()` and requires Google Chrome.
- The export waits before capture (`wait = 8`) so converted output images can finish loading.
- Output images are rendered with eager loading in newly generated HTML.
- For older HTML files that still contain `loading="lazy"`, export auto-patches those tags to `loading="eager"` in a temporary copy before printing.
- PDF bookmarks/outlines are enabled (`outline = TRUE`) so heading navigation appears in PDF viewers.

TOC behavior:
- Sidebar TOC uses output `title_1` and `title_2` labels.
- A full in-document TOC is rendered in the report body so both HTML and PDF include it.

---

## How to add a new domain

1. Add rows to `manifest.csv` with the new domain code in the `domain` column.
2. To assign a custom accent color, edit `R/utils.R` → `domain_colors()` and add an entry.
3. To add a human-readable label, edit `R/utils.R` → `domain_label()`.
4. Re-run `render.R`. The domain separator card and TOC entry appear automatically.

---

## RTF conversion troubleshooting

### Conversion strategy reference

| Strategy | When to use |
|----------|-------------|
| `"auto"` | Default. Tries ImageMagick first; falls back to LibreOffice if quality check fails. |
| `"magick_only"` | Force ImageMagick only. Fails loudly on bad output. Fast. |
| `"lo_only"` | Force LibreOffice only. Best fidelity for complex SAS RTF tables. Slower. |
| `"lo_preferred"` | Use LibreOffice if found; otherwise fall back to ImageMagick. |

### Quality check

After ImageMagick conversion, the system checks:
- Image width ≥ 800 px
- Image height ≥ 200 px
- Not a blank/white image (mean gray < 250)
- File size > 5 KB

If any check fails in `"auto"` mode, the LibreOffice fallback is triggered. Details are logged to `cache/render_log.csv`.

### LibreOffice and SAS RTF quirks

SAS RTF output uses non-standard font names (e.g. `Courier New`, `Arial`) that may be substituted by LibreOffice on headless Linux servers, causing layout shifts.

**Mitigation**: Install Microsoft core fonts:
```bash
sudo apt install ttf-mscorefonts-installer
fc-cache -fv
```

Or create a LibreOffice font substitution config at `~/.config/libreoffice/4/user/registrymodifications.xcu` mapping `Courier New → Liberation Mono`.

### ImageMagick policy errors

If you see `not authorized` errors on Linux, ImageMagick's security policy may block certain delegates. Edit `/etc/ImageMagick-6/policy.xml` and change:
```xml
<!-- <policy domain="coder" rights="none" pattern="RTF" /> -->
```
to allow the RTF coder.

### Ghostscript delegate errors

If you see errors like `FailedToExecuteCommand "gs"` or `InvokeGhostscriptDelegate`,
Ghostscript is not installed or not discoverable by ImageMagick.

Fix steps:
1. Install Ghostscript.
2. Restart R/RStudio.
3. If still failing, set `GHOSTSCRIPT_PATH` in `.Renviron` to the executable path.
4. Install `pdftools` so LO-generated PDFs can render without Ghostscript:
   `install.packages("pdftools")`
5. Re-knit and check `cache/render_log.csv` for `conversion_method != placeholder`.

### Cache directory

Converted PNGs are cached in `./cache/` keyed by `md5(rtf_file) + dpi + method`. To force reconversion, delete `./cache/` or the specific `.png` file.

### Render log

`cache/render_log.csv` is written after every knit with columns:
- `output_id`, `filename`, `include`
- `conversion_method` — `magick | libreoffice | placeholder`
- `quality_check_pass` — `TRUE | FALSE | NA`

---

## File structure

```

Additional files:
- `pdf_export_app.R` - standalone click UI for HTML-to-PDF export.
- `R/pdf_export.R` - shared HTML-to-PDF helper used by CLI and UI.
safety-report/
├── report.Rmd              Main R Markdown document
├── render.R                CLI render script
├── manifest.csv            Output manifest (edit this)
├── manifest_template.csv   Blank manifest with column documentation
├── R/
│   ├── utils.R             Domain palette, badges, LibreOffice/Ghostscript detection
│   ├── convert_rtf.R       RTF-to-PNG conversion + caching + quality check
│   ├── build_toc.R         TOC data structure + sidebar/header HTML
│   └── render_section.R    Section HTML renderers (title page, outputs, etc.)
├── css/
│   └── report.css          Layout, sidebar, cards, print styles
├── js/
│   ├── toc.js              Scroll-spy, search, collapse/expand
│   └── toc_include.html    Script include shim for rmarkdown
└── outputs/
    └── rtf/                Place SAS RTF files here
```
