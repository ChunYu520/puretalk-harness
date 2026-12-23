param([string]$Browser='C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe')
$ErrorActionPreference='Stop'
Set-Location (Resolve-Path (Join-Path $PSScriptRoot '../..'))
if (!(Test-Path $Browser)) {throw 'Provide a Chromium browser with -Browser'}
function Invoke-TestNode([string]$Script,[string[]]$Arguments=@()) {
    & node $Script @Arguments
    if ($LASTEXITCODE) {throw "Failed: $Script"}
}
function Invoke-CardTest {
    & ./scripts/local-python/check-cards.ps1
    if ($LASTEXITCODE) {throw 'Kotlin card test failed'}
}
$before=$env:CHECK_RESULTS
try {
    $env:CHECK_RESULTS='0'
    Invoke-TestNode scripts/local-python/check-zip.cjs
    Invoke-TestNode scripts/local-python/check-welcome.cjs
    Invoke-TestNode scripts/local-python/check.cjs
    Invoke-TestNode scripts/local-dsh/check-host.cjs
    Invoke-CardTest
    Invoke-TestNode scripts/local-python/check-browser.cjs @($Browser)
    $env:CHECK_RESULTS='1'
    Invoke-CardTest
    Invoke-TestNode scripts/local-python/check-native.cjs
    Invoke-TestNode scripts/local-python/check-sqlite.cjs
    Invoke-TestNode scripts/local-dsh/check-runtime-cache.cjs
    Invoke-TestNode scripts/local-dsh/check-composer.cjs
} finally {
    $env:CHECK_RESULTS=$before
}
