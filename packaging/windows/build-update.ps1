param(
    [Parameter(Mandatory = $true)][string]$Version,
    [switch]$SelfTest
)

$ErrorActionPreference = "Stop"

function Get-UpdateVersion([string]$value) {
    if ($value -notmatch '^(\d+)\.(\d+)\.(\d+)$') {
        throw "Version must use MAJOR.MINOR.PATCH: $value"
    }
    $parts = @([int64]$matches[1], [int64]$matches[2], [int64]$matches[3])
    if ($parts | Where-Object { $_ -gt 999 }) {
        throw "Each version component must be between 0 and 999: $value"
    }
    return [int]($parts[0] * 1000000 + $parts[1] * 1000 + $parts[2])
}

if ($SelfTest) {
    if ((Get-UpdateVersion "0.1.3") -ne 1003) { throw "0.1.3 conversion failed" }
    if ((Get-UpdateVersion "1.2.34") -ne 1002034) { throw "1.2.34 conversion failed" }
    Write-Host "self-test ok"
    exit 0
}

$updateVersion = Get-UpdateVersion $Version
$root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$releaseDir = Join-Path $root "desktop\out\Release"
$outputDir = Join-Path $root "dist\windows"
$stage = Join-Path $root "dist\.update-stage"
$packer = Join-Path $releaseDir "Packer.exe"

foreach ($file in @("Telegram.exe", "Updater.exe", "Packer.exe")) {
    if (-not (Test-Path -LiteralPath (Join-Path $releaseDir $file))) {
        throw "Missing desktop\out\Release\$file. Run the Windows build first."
    }
}

if (Test-Path -LiteralPath $stage) {
    Remove-Item -LiteralPath $stage -Recurse -Force
}
New-Item -ItemType Directory -Path $stage | Out-Null
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null

try {
    Copy-Item -LiteralPath (Join-Path $releaseDir "Telegram.exe") `
        -Destination (Join-Path $stage "MoonlitGram.exe")
    Copy-Item -LiteralPath (Join-Path $releaseDir "Updater.exe") -Destination $stage

    $packerArgs = @(
        "-version", [string]$updateVersion,
        "-path", "MoonlitGram.exe",
        "-path", "Updater.exe",
        "-target", "win64"
    )
    $d3dRelative = "modules\x64\d3d\d3dcompiler_47.dll"
    $d3dSource = Join-Path $releaseDir $d3dRelative
    if (Test-Path -LiteralPath $d3dSource) {
        $d3dTarget = Join-Path $stage $d3dRelative
        New-Item -ItemType Directory -Path (Split-Path $d3dTarget) -Force | Out-Null
        Copy-Item -LiteralPath $d3dSource -Destination $d3dTarget
        $packerArgs += @("-path", $d3dRelative)
    }

    Push-Location $stage
    try {
        & $packer @packerArgs
        if ($LASTEXITCODE -ne 0) { throw "Packer failed." }
    } finally {
        Pop-Location
    }

    $packageName = "tx64upd$updateVersion"
    $package = Join-Path $outputDir $packageName
    Copy-Item -LiteralPath (Join-Path $stage $packageName) -Destination $package -Force

    $manifest = Join-Path $outputDir "current4"
    $json = @{
        win64 = @{ stable = @{ released = $updateVersion; link = "/$packageName" } }
    } | ConvertTo-Json -Compress
    [IO.File]::WriteAllText($manifest, $json, [Text.UTF8Encoding]::new($false))

    Write-Output $package
    Write-Output $manifest
} finally {
    if (Test-Path -LiteralPath $stage) {
        Remove-Item -LiteralPath $stage -Recurse -Force
    }
}
