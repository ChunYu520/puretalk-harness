param([switch]$ReuseDependencies)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$version = (Get-Content (Join-Path $PSScriptRoot 'package.json') -Raw | ConvertFrom-Json).dependencies.'@deepseek-ai/dsh'
if ($version -notmatch '^\d+\.\d+\.\d+(-[a-zA-Z0-9.-]+)?$') { throw 'Pin an exact DSH version.' }
$work = Join-Path $repo ".hvigor/local-dsh-$version"
$bundle = Join-Path $repo 'entry/src/main/resources/rawfile/local-dsh.zip'
New-Item -ItemType Directory -Path $work,(Split-Path -Parent $bundle) -Force | Out-Null

$nodeVersion = '24.20.0'
$archive = Join-Path $work 'libnode_harmony_arm64.tar.gz'
if (!(Test-Path -LiteralPath $archive)) {
    Invoke-WebRequest -ErrorAction Stop -Uri "https://github.com/lakutata/libnode/releases/download/v$nodeVersion/libnode_harmony_arm64.tar.gz" -OutFile $archive
}
$expected = '8c10157b347c19ce3d48a952447aff9ef4fcf6e34a9969861b46f214fa47fcac'
if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expected) {
    throw 'The bundled Node.js archive failed its SHA-256 check.'
}
$node = Join-Path $work 'libnode_harmony_arm64'
if (!(Test-Path -LiteralPath (Join-Path $node 'lib/libnode.so'))) {
    tar -xf $archive -C $work
    if ($LASTEXITCODE -ne 0) { throw 'Could not extract the Node.js runtime.' }
}
$nativeLibs = Join-Path $repo 'entry/libs/arm64-v8a'
$headers = Join-Path $repo 'entry/src/main/cpp/local-node-headers'
New-Item -ItemType Directory -Path $nativeLibs,$headers -Force | Out-Null
node (Join-Path $PSScriptRoot 'disable-io-uring.cjs') (Join-Path $node 'lib/libnode.so') (Join-Path $nativeLibs 'libnode.so')
if ($LASTEXITCODE -ne 0) { throw 'Could not prepare the Node.js epoll fallback for HarmonyOS.' }
foreach ($name in @('node_api.h','node_api_types.h','js_native_api.h','js_native_api_types.h')) {
    Copy-Item -LiteralPath (Join-Path $node "include/node/$name") -Destination $headers -Force
}

foreach ($name in @('package.json','bootstrap.cjs','transport.cjs','mobile.patch.yml','reply-components.md')) {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination $work -Force
}
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'compat') -Destination $work -Recurse -Force
if (!$ReuseDependencies) {
    npm.cmd install --prefix $work --cache (Join-Path $work 'npm-cache') --os=openharmony --cpu=arm64 --ignore-scripts --no-audit --no-fund
    if ($LASTEXITCODE -ne 0) { throw 'Could not install the pinned DeepSeek Harness packages.' }
}
$installed = (Get-Content (Join-Path $work 'node_modules/@deepseek-ai/dsh/package.json') -Raw | ConvertFrom-Json).version
if ($installed -ne $version) { throw "DSH version mismatch ($installed / $version). Re-run without -ReuseDependencies." }
$facadeTarget = Join-Path $work 'node_modules/ohdsh-api-facade'
New-Item -ItemType Directory -Force -Path $facadeTarget | Out-Null
Copy-Item -Path (Join-Path $PSScriptRoot 'vendor/ohdsh-api-facade/*') -Destination $facadeTarget -Recurse -Force
node (Join-Path $PSScriptRoot 'patch-presets.cjs') $work
if ($LASTEXITCODE -ne 0) { throw 'Could not prepare the on-device agent presets.' }
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'vendor/dsh-host-plugin-inventory-index.js') `
    -Destination (Join-Path $work 'node_modules/@deepseek-ai/dsh-host-plugin-inventory/lib/index.js') -Force

# The portable flock extension is a signed HAP library, so Node loads it from the packaged directory.
$flock = Join-Path $work 'node_modules/@deepseek-ai/node-addon-system/lib/flock.js'
$content = [IO.File]::ReadAllText($flock)
if (!$content.Contains('PURETALK_OHOS_FLOCK')) {
    $mark = '    const { platform, arch } = process;'
    if (!$content.Contains($mark)) { throw 'The DSH flock package no longer matches the expected version.' }
    $shim = @'
    // PURETALK_OHOS_FLOCK
    if (process.platform === 'openharmony') {
        const addon = { exports: {} };
        process.dlopen(addon, '/data/storage/el1/bundle/libs/arm64/libsystem.so');
        return binding = addon.exports;
    }
'@
    [IO.File]::WriteAllText($flock, $content.Replace($mark, "$shim`n$mark"))
}

node (Join-Path $PSScriptRoot 'patch-attachments.cjs') $work
if ($LASTEXITCODE -ne 0) { throw 'Could not verify the HarmonyOS attachment boundary.' }

$pending = "$bundle.building"
$stream = [IO.File]::Open($pending, [IO.FileMode]::Create)
$zip = [IO.Compression.ZipArchive]::new($stream, [IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($name in @('bootstrap.cjs','transport.cjs','mobile.patch.yml','reply-components.md','compat','node_modules')) {
        foreach ($file in Get-ChildItem -LiteralPath (Join-Path $work $name) -File -Recurse -Force) {
            $relative = [IO.Path]::GetRelativePath($work, $file.FullName).Replace('\', '/')
            if ($relative -match '(^|/)\.bin/|\.(map|exe|dll|pdb|node)$') { continue }
            $null = [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $file.FullName, $relative, [IO.Compression.CompressionLevel]::Optimal)
        }
    }
} finally {
    $zip.Dispose()
    $stream.Dispose()
}
Move-Item -LiteralPath $pending -Destination $bundle -Force
& (Join-Path $PSScriptRoot 'write-runtime-id.ps1') -Version $version -Bundle $bundle
Write-Output $bundle
