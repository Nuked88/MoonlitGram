param(
    [Parameter(Mandatory = $true)]
    [string]$Version
)

$ErrorActionPreference = "Stop"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$android = Join-Path $root "android"
$firebase = Join-Path $root "google-services.json"
$firebaseTarget = Join-Path $android "app\google-services.json"
$firebaseBackup = [IO.Path]::GetTempFileName()
$localProperties = Get-Content -Raw -LiteralPath (Join-Path $android "local.properties")

if (-not (Test-Path -LiteralPath $firebase)) {
    throw "Missing google-services.json in $root"
}
if ($localProperties -notmatch "(?m)^keystore\.file=.+$") {
    throw "Android release keystore is not configured in local.properties."
}
$packages = @((Get-Content -Raw -LiteralPath $firebase | ConvertFrom-Json).client |
    ForEach-Object { $_.client_info.android_client_info.package_name })
if ($packages -notcontains "com.telefax.client") {
    throw "google-services.json is not configured for com.telefax.client."
}

Copy-Item -LiteralPath $firebaseTarget -Destination $firebaseBackup -Force
try {
    Copy-Item -LiteralPath $firebase -Destination $firebaseTarget -Force
    Push-Location $android
    try {
        $env:GIT_CONFIG_COUNT = "1"
        $env:GIT_CONFIG_KEY_0 = "safe.directory"
        $env:GIT_CONFIG_VALUE_0 = "*"
        & .\gradlew.bat :app:packageLatestUniversalRelease -x updateLanguages --no-daemon
        if ($LASTEXITCODE -ne 0) {
            throw "Android release build failed."
        }
    } finally {
        Pop-Location
    }
} finally {
    Copy-Item -LiteralPath $firebaseBackup -Destination $firebaseTarget -Force
    Remove-Item -LiteralPath $firebaseBackup -Force
}

$buildConfig = Join-Path $android "app\build\generated\source\buildConfig\latestUniversal\release\org\thunderdog\challegram\BuildConfig.java"
if (-not (Select-String -Quiet -LiteralPath $buildConfig -Pattern "EXPERIMENTAL = false")) {
    throw "Release was unexpectedly marked as experimental."
}

$apk = Get-ChildItem -LiteralPath (Join-Path $android "app\build\outputs\apk\latestUniversal\release") -Filter *.apk |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1
if (-not $apk) {
    throw "Release APK not found."
}

$dist = Join-Path $root "dist\android"
New-Item -ItemType Directory -Path $dist -Force | Out-Null
$output = Join-Path $dist "MoonlitGram-$Version-universal-release.apk"
Copy-Item -LiteralPath $apk.FullName -Destination $output -Force
& (Join-Path $PSScriptRoot "sign-local.ps1") -ApkPath $output

Write-Host $output
