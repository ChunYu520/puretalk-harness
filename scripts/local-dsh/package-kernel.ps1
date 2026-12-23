param([switch]$InitializeKey)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$secret = Join-Path $repo 'keystore/puretalk-kernel-signing.dpapi'
$public = Join-Path $repo 'entry/src/main/ets/kuikly/native/DshKernelKey.ets'
$archive = Join-Path $repo 'entry/src/main/resources/rawfile/local-dsh.zip'
$version = (Get-Content "$PSScriptRoot/package.json" -Raw | ConvertFrom-Json).dependencies.'@deepseek-ai/dsh'
if ($version -notmatch '^\d+\.\d+\.\d+(-[a-zA-Z0-9.-]+)?$') { throw 'Invalid version' }
$sha = (Get-FileHash $archive -Algorithm SHA256).Hash.ToLowerInvariant()
$zip = [IO.Compression.ZipFile]::OpenRead($archive)
try {
    if ($zip.Entries.Count -gt 100000 -or ($zip.Entries | Measure-Object Length -Sum).Sum -gt 1536MB) { throw 'Kernel too large' }
    foreach ($entry in $zip.Entries) {
        if ($entry.FullName -match '(^/|\\|:|(^|/)\.\.(/|$))' -or (($entry.ExternalAttributes -shr 16) -band 0xf000) -eq 0xa000) {
            throw 'Unsafe ZIP entry'
        }
    }
    foreach ($name in @('bootstrap.cjs','transport.cjs','mobile.patch.yml','node_modules/@deepseek-ai/dsh/lib/bin.js','node_modules/ohdsh-api-facade/lib/index.js')) {
        if (!$zip.GetEntry($name)) { throw "Missing $name" }
    }
    $reader = [IO.StreamReader]::new($zip.GetEntry('node_modules/@deepseek-ai/dsh/package.json').Open())
    try {
        if (($reader.ReadToEnd() | ConvertFrom-Json).version -ne $version) { throw 'DSH version mismatch' }
    } finally { $reader.Dispose() }
} finally { $zip.Dispose() }
if ((Get-Item $archive).Length -gt 300MB) { throw 'Archive too large' }
$rsa = [Security.Cryptography.RSA]::Create(2048)
try {
    if ($InitializeKey) {
        if ((Test-Path $secret) -or (Test-Path $public)) { throw 'Existing signing identity. Refusing to overwrite.' }
        $sealed = [Security.Cryptography.ProtectedData]::Protect($rsa.ExportPkcs8PrivateKey(), $null, 'CurrentUser')
        [IO.File]::WriteAllBytes($secret, $sealed)
        $spki = [Convert]::ToBase64String($rsa.ExportSubjectPublicKeyInfo())
        [IO.File]::WriteAllText($public, "export const KERNEL_KEY = '$spki';`n")
    } else {
        $raw = [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($secret), $null, 'CurrentUser')
        try { $read = 0; $rsa.ImportPkcs8PrivateKey($raw, [ref]$read) } finally { [Array]::Clear($raw) }
        $spki = [Convert]::ToBase64String($rsa.ExportSubjectPublicKeyInfo())
        if (!(Get-Content $public -Raw).Contains("'$spki'")) { throw 'Signing identity mismatch' }
    }
    $message = "PTK1|puretalk-ohos-arm64-v1|$version|$sha"
    $sig = $rsa.SignData([Text.Encoding]::ASCII.GetBytes($message), [Security.Cryptography.HashAlgorithmName]::SHA256,
        [Security.Cryptography.RSASignaturePadding]::Pkcs1)
    $header = "$message|$([Convert]::ToBase64String($sig))"
    if ($header.Length -gt 512) { throw 'Header too long' }
    $dir = Join-Path $repo 'entry/build/default/outputs/default'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $out = Join-Path $dir "PureTalk-$version.ptk"
    $file = [IO.File]::Create("$out.tmp")
    try {
        $file.Write([Text.Encoding]::ASCII.GetBytes($header.PadRight(512)))
        $inputZip = [IO.File]::OpenRead($archive)
        try { $inputZip.CopyTo($file) } finally { $inputZip.Dispose() }
    } finally { $file.Dispose() }
    [IO.File]::Move("$out.tmp", $out, $true)
    Write-Output $out
} finally { $rsa.Dispose() }
