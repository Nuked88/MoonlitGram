param([switch]$SelfTest)

$ErrorActionPreference = "Stop"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

# "0.1.2" -> "0.1.3", "0.1.2-test" -> "0.1.3". Bumps the last number it finds,
# so it also copes with a two-part version like "1.4".
function Get-NextVersion([string]$previous) {
    if ($previous -notmatch '^(\d+(?:\.\d+)*)') { return "0.1.0" }
    $parts = $matches[1].Split('.')
    $parts[-1] = [string]([int]$parts[-1] + 1)
    return ($parts -join '.')
}

if ($SelfTest) {
    $cases = @{
        "0.1.2"      = "0.1.3"
        "0.1.9"      = "0.1.10"
        "0.1.2-test" = "0.1.3"
        "1.4"        = "1.5"
        "garbage"    = "0.1.0"
    }
    foreach ($case in $cases.GetEnumerator()) {
        $got = Get-NextVersion $case.Key
        if ($got -ne $case.Value) {
            throw "Get-NextVersion('$($case.Key)') = '$got', expected '$($case.Value)'"
        }
    }
    Write-Host "self-test ok"
    exit 0
}

Set-Location $root

# --- version -----------------------------------------------------------------

$previous = (& git tag --list "v*" --sort=-v:refname | Select-Object -First 1)
if ($previous) { $previous = $previous.Substring(1) } else { $previous = "0.0.0" }
$suggested = Get-NextVersion $previous

Write-Host ""
Write-Host "  MoonlitGram release" -ForegroundColor Cyan
Write-Host "  ultima versione rilasciata: $previous"
Write-Host ""
$version = Read-Host "  nuova versione [$suggested]"
if (-not $version) { $version = $suggested }
$version = $version.Trim().TrimStart('v')

if ($version -notmatch '^[0-9A-Za-z][0-9A-Za-z._-]*$') {
    throw "Versione non valida: $version"
}
if (& git tag --list "v$version") {
    throw "Il tag v$version esiste gia'."
}

$branch = (& git rev-parse --abbrev-ref HEAD)
Write-Host ""
Write-Host "  branch:    $branch"
Write-Host "  versione:  $version"
Write-Host ""
if ((Read-Host "  procedo? [s/N]") -notmatch '^[sSyY]') { exit 1 }

# --- build (nothing is committed or pushed until this succeeds) --------------

Write-Host ""
Write-Host "==> build Telegram.exe" -ForegroundColor Cyan
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root "packaging\windows\build-production.ps1")
if ($LASTEXITCODE -ne 0) { throw "Build fallita, non committo niente." }

Write-Host ""
Write-Host "==> installer" -ForegroundColor Cyan
$installer = & powershell -NoProfile -ExecutionPolicy Bypass `
    -File (Join-Path $root "packaging\windows\build-installer.ps1") -Version $version |
    Select-Object -Last 1
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $installer)) {
    throw "Installer non generato, non committo niente."
}

Write-Host ""
Write-Host "==> APK Android" -ForegroundColor Cyan
# Telegram X is still tracked as a patch, unlike tdesktop.
& git -C "$root\android" apply --check "..\patches\android.patch" 2>$null
if ($LASTEXITCODE -eq 0) {
    & git -C "$root\android" apply "..\patches\android.patch"
    if ($LASTEXITCODE -ne 0) { throw "android.patch non si applica." }
} else {
    & git -C "$root\android" apply --reverse --check "..\patches\android.patch" 2>$null
    if ($LASTEXITCODE -ne 0) { throw "android.patch non si applica ne' e' gia' applicata." }
}
$apk = & powershell -NoProfile -ExecutionPolicy Bypass `
    -File (Join-Path $root "packaging\android\build-release.ps1") -Version $version |
    Select-Object -Last 1
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $apk)) {
    throw "APK non generato, non committo niente."
}

$artifacts = @($installer, $apk)
$shaFile = Join-Path $root "dist\SHA256SUMS.txt"
$artifacts | ForEach-Object {
    "$((Get-FileHash -Algorithm SHA256 -LiteralPath $_).Hash.ToLower())  $(Split-Path $_ -Leaf)"
} | Set-Content -LiteralPath $shaFile -Encoding ascii

# --- commit and push ---------------------------------------------------------

Write-Host ""
Write-Host "==> commit e push" -ForegroundColor Cyan

# Our tdesktop changes live on the moonlitgram branch of the fork; push them
# first, otherwise the submodule pointer we are about to record is unreachable.
if (& git -C "$root\desktop" status --porcelain) {
    throw "desktop ha modifiche non committate. Committale sul branch moonlitgram e rilancia."
}
& git -C "$root\desktop" push fork moonlitgram
if ($LASTEXITCODE -ne 0) { throw "Push del fork tdesktop fallito." }

# --ignore-submodules=dirty: the android patch leaves that submodule's working
# tree dirty by design, and it must not look like something to commit.
if (& git status --porcelain --untracked-files=no --ignore-submodules=dirty) {
    & git add -A
    & git commit -m "MoonlitGram $version"
    if ($LASTEXITCODE -ne 0) { throw "Commit fallito." }
}

& git tag -a "v$version" -m "MoonlitGram $version"
& git push origin $branch
if ($LASTEXITCODE -ne 0) { throw "Push fallito." }
& git push origin "v$version"
if ($LASTEXITCODE -ne 0) { throw "Push del tag fallito." }

# --- release -----------------------------------------------------------------

Write-Host ""
Write-Host "==> release su GitHub" -ForegroundColor Cyan
& gh release create "v$version" @artifacts $shaFile `
    --title "MoonlitGram $version" `
    --notes "Build locale da $branch."
if ($LASTEXITCODE -ne 0) { throw "Creazione della release fallita." }

Write-Host ""
Write-Host "  fatto: v$version" -ForegroundColor Green
$artifacts | ForEach-Object { Write-Host "  $_" }
