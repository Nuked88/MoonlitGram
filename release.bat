@echo off
setlocal EnableExtensions

set "VERSION=%~1"
if not defined VERSION goto usage

git -c safe.directory=* check-ref-format "refs/tags/v%VERSION%" >nul 2>&1
if errorlevel 1 (
  echo Invalid version: %VERSION%
  exit /b 2
)

for /f "delims=" %%B in ('git -c safe.directory^=* branch --show-current') do set "BRANCH=%%B"
if /I not "%BRANCH%"=="main" (
  echo Releases must be created from main. Current branch: %BRANCH%
  exit /b 1
)

set "DIRTY="
for /f "delims=" %%S in ('git -c safe.directory^=* status --porcelain --untracked-files^=normal --ignore-submodules^=dirty') do set "DIRTY=1"
if defined DIRTY (
  echo The working tree is not clean.
  exit /b 1
)

git -c safe.directory=* fetch origin main || exit /b 1
for /f "delims=" %%H in ('git -c safe.directory^=* rev-parse HEAD') do set "LOCAL=%%H"
for /f "delims=" %%H in ('git -c safe.directory^=* rev-parse origin/main') do set "REMOTE=%%H"
if /I not "%LOCAL%"=="%REMOTE%" (
  echo main is not synchronized with origin/main.
  exit /b 1
)

git -c safe.directory=* rev-parse --verify --quiet "refs/tags/v%VERSION%" >nul
if not errorlevel 1 (
  echo Tag v%VERSION% already exists locally.
  exit /b 1
)

git -c safe.directory=* tag -a "v%VERSION%" -m "MoonlitGram %VERSION%" || exit /b 1
git -c safe.directory=* push origin "v%VERSION%" || exit /b 1

echo.
echo Release build started:
echo https://github.com/Nuked88/MoonlitGram/actions/workflows/release.yml
exit /b 0

:usage
echo Usage: release.bat VERSION
echo Example: release.bat 0.1.2
exit /b 2
