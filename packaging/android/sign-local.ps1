param(
    [Parameter(Mandatory = $true)]
    [string]$ApkPath
)

$ErrorActionPreference = "Stop"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$keystore = Join-Path $root "signing\telefax-debug.keystore"
if (-not (Test-Path -LiteralPath $keystore)) {
    Write-Warning "Local MoonlitGram debug keystore not found; using Gradle's default signature."
    exit 0
}

$properties = @{}
Get-Content -LiteralPath (Join-Path $root "android\local.properties") | ForEach-Object {
    if ($_ -match "^([^#=]+)=(.*)$") {
        $properties[$matches[1].Trim()] = $matches[2].Trim()
    }
}
$sdk = $properties["sdk.dir"] -replace "\\:", ":" -replace "\\\\", "\"
$buildTools = Get-ChildItem -LiteralPath (Join-Path $sdk "build-tools") -Directory |
    Sort-Object Name -Descending |
    Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName "apksigner.bat") } |
    Select-Object -First 1
if (-not $buildTools) {
    throw "Android apksigner not found."
}

& (Join-Path $buildTools.FullName "apksigner.bat") sign `
    --ks $keystore `
    --ks-key-alias androiddebugkey `
    --ks-pass pass:android `
    --key-pass pass:android `
    $ApkPath
if ($LASTEXITCODE -ne 0) {
    throw "APK signing failed."
}

& (Join-Path $buildTools.FullName "apksigner.bat") verify $ApkPath
if ($LASTEXITCODE -ne 0) {
    throw "APK signature verification failed."
}

Write-Host "APK signed with the local MoonlitGram debug key."
