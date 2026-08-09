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

function Get-UpdateVersion([string]$value) {
    if ($value -notmatch '^(\d+)\.(\d+)\.(\d+)$') {
        throw "La versione deve essere MAJOR.MINOR.PATCH: $value"
    }
    $parts = @([int64]$matches[1], [int64]$matches[2], [int64]$matches[3])
    if ($parts | Where-Object { $_ -gt 999 }) {
        throw "Ogni parte della versione deve essere tra 0 e 999: $value"
    }
    return [int]($parts[0] * 1000000 + $parts[1] * 1000 + $parts[2])
}

function Push-GitRef(
    [string]$repository,
    [string]$remote,
    [string]$ref,
    [string]$label
) {
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        & git -C $repository push $remote $ref
        if ($LASTEXITCODE -eq 0) { return }
        if ($attempt -lt 3) {
            Write-Warning "$label fallito, nuovo tentativo ($($attempt + 1)/3)..."
            Start-Sleep -Seconds (3 * $attempt)
        }
    }
    throw "$label fallito dopo 3 tentativi."
}

function Push-BranchIfAhead(
    [string]$repository,
    [string]$remote,
    [string]$branch,
    [string]$label
) {
    $ahead = & git -C $repository rev-list --count "$remote/$branch..HEAD"
    if ($LASTEXITCODE -ne 0) { throw "Impossibile verificare $label." }
    if ([int]$ahead -gt 0) {
        Push-GitRef $repository $remote $branch $label
    } else {
        Write-Host "$label gia' sincronizzato."
    }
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
    if ((Get-UpdateVersion "0.1.3") -ne 1003) {
        throw "Get-UpdateVersion('0.1.3') failed"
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

$updateVersion = Get-UpdateVersion $version
if (& git tag --list "v$version") {
    throw "Il tag v$version esiste gia'."
}

$branch = (& git rev-parse --abbrev-ref HEAD)
Write-Host ""
Write-Host "  branch:    $branch"
Write-Host "  versione:  $version"
Write-Host ""
if ((Read-Host "  procedo? [s/N]") -notmatch '^[sSyY]') { exit 1 }

$versionHeader = Join-Path $root "desktop\Telegram\SourceFiles\core\version.h"
$versionHeaderRelative = "Telegram/SourceFiles/core/version.h"
$desktopChanges = @(& git -C "$root\desktop" status --porcelain)
$unexpected = @($desktopChanges | Where-Object { $_ -notmatch 'Telegram/SourceFiles/core/version\.h$' })
if ($unexpected) {
    throw "desktop ha modifiche non committate. Committale e rilancia."
}
$versionSource = Get-Content -LiteralPath $versionHeader -Raw
$updatedVersionSource = $versionSource -replace `
    'constexpr auto MoonlitVersion = \d+;', `
    "constexpr auto MoonlitVersion = $updateVersion;"
if ($updatedVersionSource -eq $versionSource -and
    $versionSource -notmatch "constexpr auto MoonlitVersion = $updateVersion;") {
    throw "MoonlitVersion non trovato in core/version.h."
}
[IO.File]::WriteAllText(
    $versionHeader,
    $updatedVersionSource,
    [Text.UTF8Encoding]::new($false))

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
Write-Host "==> pacchetto aggiornamento" -ForegroundColor Cyan
& powershell -NoProfile -ExecutionPolicy Bypass `
    -File (Join-Path $root "packaging\windows\build-update.ps1") -Version $version
$updateExitCode = $LASTEXITCODE
$updateArtifacts = @(
    (Join-Path $root "dist\windows\tx64upd$updateVersion"),
    (Join-Path $root "dist\windows\current4")
)
if ($updateExitCode -ne 0) {
    throw "Pacchetto aggiornamento non generato, non committo niente."
}
$updateArtifacts | ForEach-Object {
    if (-not (Test-Path -LiteralPath $_)) {
        throw "Artefatto aggiornamento mancante: $_"
    }
}

Write-Host ""
Write-Host "==> APK Android" -ForegroundColor Cyan
# The windows build scripts patch libvpx and ffmpeg in place, so those two
# nested submodules are always dirty and say nothing about our own changes.
if (& git -C "$root\android" status --porcelain --ignore-submodules=dirty) {
    throw "android ha modifiche non committate. Committale sul branch moonlitgram e rilancia."
}
Push-BranchIfAhead "$root\android" fork moonlitgram "Fork Telegram X"

$apk = & powershell -NoProfile -ExecutionPolicy Bypass `
    -File (Join-Path $root "packaging\android\build-release.ps1") -Version $version |
    Select-Object -Last 1
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $apk)) {
    throw "APK non generato, non committo niente."
}

$artifacts = @($installer, $apk) + $updateArtifacts
$shaFile = Join-Path $root "dist\SHA256SUMS.txt"
$artifacts | ForEach-Object {
    "$((Get-FileHash -Algorithm SHA256 -LiteralPath $_).Hash.ToLower())  $(Split-Path $_ -Leaf)"
} | Set-Content -LiteralPath $shaFile -Encoding ascii

# --- commit and push ---------------------------------------------------------

Write-Host ""
Write-Host "==> commit e push" -ForegroundColor Cyan

# Our tdesktop changes live on the moonlitgram branch of the fork; push them
# first, otherwise the submodule pointer we are about to record is unreachable.
$desktopChanges = @(& git -C "$root\desktop" status --porcelain)
$unexpected = @($desktopChanges | Where-Object { $_ -notmatch 'Telegram/SourceFiles/core/version\.h$' })
if ($unexpected) {
    throw "desktop contiene modifiche inattese; non pubblico la release."
}
& git -C "$root\desktop" diff --quiet -- $versionHeaderRelative
if ($LASTEXITCODE -ne 0) {
    & git -C "$root\desktop" add -- $versionHeaderRelative
    & git -C "$root\desktop" commit -m "MoonlitGram $version"
    if ($LASTEXITCODE -ne 0) { throw "Commit versione desktop fallito." }
}
Push-BranchIfAhead "$root\desktop" fork moonlitgram "Fork tdesktop"

# --ignore-submodules=dirty: the android patch leaves that submodule's working
# tree dirty by design, and it must not look like something to commit.
if (& git status --porcelain --untracked-files=no --ignore-submodules=dirty) {
    & git add -- desktop
    & git diff --cached --quiet
    if ($LASTEXITCODE -ne 0) {
        & git commit -m "MoonlitGram $version"
        if ($LASTEXITCODE -ne 0) { throw "Commit fallito." }
    }
}

& git tag -a "v$version" -m "MoonlitGram $version"
Push-BranchIfAhead $root origin $branch "Branch $branch"
Push-GitRef $root origin "v$version" "Tag v$version"

# --- release -----------------------------------------------------------------

Write-Host ""
Write-Host "==> release su GitHub" -ForegroundColor Cyan
# La rete verso api.github.com cade a raffiche, spesso a meta' upload.
# Percio': prima il guscio vuoto come draft (chiamata piccola), poi gli asset
# con retry, e solo alla fine la pubblicazione. Un "create" con gli asset
# dentro, se cade a meta', lascia dietro un draft orfano e il tentativo dopo
# ne crea un altro; cosi' invece il draft esistente viene riusato.
# Il create si rilancia a ogni giro e dal secondo in poi fallisce con "already
# exists": e' atteso, infatti a decidere il retry e' solo l'esito dell'upload.
# Niente "gh release view" per sondare: con ErrorActionPreference=Stop lo
# stderr di un comando nativo, catturato in una condizione, e' terminante.
for ($attempt = 1; $attempt -le 5; $attempt++) {
    & gh release create "v$version" --draft `
        --title "MoonlitGram $version" `
        --notes "Build locale da $branch."
    & gh release upload "v$version" @artifacts $shaFile --clobber
    if ($LASTEXITCODE -eq 0) { break }
    if ($attempt -eq 5) { throw "Upload degli asset fallito dopo 5 tentativi." }
    Write-Warning "Upload v$version fallito, nuovo tentativo ($($attempt + 1)/5)..."
    Start-Sleep -Seconds (5 * $attempt)
}
& gh release edit "v$version" --draft=false
if ($LASTEXITCODE -ne 0) { throw "Release v$version caricata ma non pubblicata." }

Write-Host ""
Write-Host "  fatto: v$version" -ForegroundColor Green
$artifacts | ForEach-Object { Write-Host "  $_" }
