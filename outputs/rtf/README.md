# outputs/rtf/

Place your pre-rendered SAS RTF files here before running `render.R`.

## File naming

File names must match the `filename` column in `manifest.csv` exactly (case-sensitive on Linux/macOS).

## Supported formats

- **RTF** (`.rtf`) — primary format; converted via ImageMagick or LibreOffice
- **PNG / JPG** — accepted directly by magick; useful for demo/testing

## Demo files

`demo_table.png` and `demo_figure.png` are auto-generated placeholders created the first time `report.Rmd` is knitted. Delete them when you add real RTF outputs.
