param(
  [string]$Version = "0.1.0",
  [string]$BinaryDir,
  [string]$OutputDir
)

$ErrorActionPreference = "Stop"
$repoRoot = (Resolve-Path "$PSScriptRoot\..\..").Path
if (-not $BinaryDir) {
  $BinaryDir = Join-Path $repoRoot "desktop\out\Release"
}
if (-not $OutputDir) {
  $OutputDir = Join-Path $repoRoot "dist\windows"
}

$binary = Join-Path $BinaryDir "Telegram.exe"
if (-not (Test-Path -LiteralPath $binary -PathType Leaf)) {
  throw "Desktop binary not found: $binary"
}

$iscc = Get-Command iscc.exe -ErrorAction SilentlyContinue
if (-not $iscc) {
  $candidates = @(
    "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
    "$env:ProgramFiles\Inno Setup 6\ISCC.exe"
  )
  $isccPath = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
  if (-not $isccPath) {
    throw "Inno Setup 6 not found. Install it with: winget install JRSoftware.InnoSetup"
  }
} else {
  $isccPath = $iscc.Source
}

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
& $isccPath `
  "/DAppVersion=$Version" `
  "/DBinaryDir=$((Resolve-Path $BinaryDir).Path)" `
  "/DSourceRoot=$repoRoot" `
  "/DOutputDir=$((Resolve-Path $OutputDir).Path)" `
  (Join-Path $PSScriptRoot "TeleFax.iss")
if ($LASTEXITCODE -ne 0) {
  throw "Inno Setup failed with exit code $LASTEXITCODE"
}

$installer = Join-Path $OutputDir "MoonlitGramSetup-$Version-x64.exe"
if (-not (Test-Path -LiteralPath $installer -PathType Leaf)) {
  throw "Installer was not generated: $installer"
}
Write-Output $installer
