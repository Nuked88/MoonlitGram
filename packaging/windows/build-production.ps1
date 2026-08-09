$ErrorActionPreference = "Stop"

$root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$propertiesPath = Join-Path $root "android\local.properties"
if (-not (Test-Path -LiteralPath $propertiesPath)) {
    throw "Missing android\local.properties."
}

$properties = @{}
Get-Content -LiteralPath $propertiesPath | ForEach-Object {
    if ($_ -match "^([^#=]+)=(.*)$") {
        $properties[$matches[1].Trim()] = $matches[2].Trim()
    }
}

$apiId = $properties["telegram.api_id"]
$apiHash = $properties["telegram.api_hash"]
if (-not $apiId -or -not $apiHash) {
    throw "Missing Telegram credentials in android\local.properties."
}

foreach ($header in @("packer_private.h", "alpha_private.h")) {
    if (-not (Test-Path -LiteralPath (Join-Path $root "DesktopPrivate\$header"))) {
        throw "Missing DesktopPrivate\$header (MoonlitGram update signing key)."
    }
}

Push-Location (Join-Path $root "desktop\Telegram")
try {
    & .\configure.bat x64 `
        "-D" "TDESKTOP_API_TEST=OFF" `
        "-D" "TDESKTOP_API_ID=$apiId" `
        "-D" "TDESKTOP_API_HASH=$apiHash" `
        "-D" "DESKTOP_APP_DISABLE_AUTOUPDATE=OFF"
    if ($LASTEXITCODE -ne 0) {
        throw "Telegram Desktop configuration failed."
    }
} finally {
    Pop-Location
}

Write-Host "Telegram Desktop production API configured."

# Codex on Windows may provide both PATH and Path. MSBuild treats them as
# duplicate keys when it starts CL.exe, so normalize the child environment.
$pathValue = $env:PATH
[Environment]::SetEnvironmentVariable("Path", $null, "Process")
[Environment]::SetEnvironmentVariable("PATH", $pathValue, "Process")
$env:MSBUILDDISABLENODEREUSE = "1"

# Cap the /MP compiler instances: one cl.exe per core reserves virtual memory
# for the precompiled header, and a full rebuild on a many-core machine runs
# past the commit limit (C3859 / C1076).
& cmake --build (Join-Path $root "desktop\out") `
    --config Release `
    --target Telegram `
    --parallel 2 `
    -- /nr:false /p:CL_MPCount=8
if ($LASTEXITCODE -ne 0) {
    throw "Telegram Desktop production build failed."
}
