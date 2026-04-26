@echo off
setlocal
cd /d "%~dp0"

where Rscript >nul 2>nul
if errorlevel 1 (
  echo Rscript was not found in PATH.
  echo Install R and ensure Rscript is available, then try again.
  pause
  exit /b 1
)

echo Starting Safety Report PDF Tool...
Rscript "%~dp0pdf_export_app.R"

if errorlevel 1 (
  echo.
  echo The app exited with an error.
  pause
)
