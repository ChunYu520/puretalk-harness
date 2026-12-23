# Keep the checked rc.3 dependency tree; refresh only the mobile adapter.
$ErrorActionPreference='Stop'
$work='.hvigor/local-dsh-0.3.0-rc.3'
$zip=(Resolve-Path entry/src/main/resources/rawfile/local-dsh.zip).Path
if ((Get-Content "$work/node_modules/@deepseek-ai/dsh/package.json" -Raw|ConvertFrom-Json).version -ne '0.3.0-rc.3'){throw 'Expected staged rc.3'}
$z=[IO.Compression.ZipFile]::OpenRead($zip)
$stream=[IO.File]::Create("$zip.new")
$out=[IO.Compression.ZipArchive]::new($stream,[IO.Compression.ZipArchiveMode]::Create)
try {
  $replace=@{}
  $pkg=[IO.StreamReader]::new($z.GetEntry('node_modules/@deepseek-ai/dsh/package.json').Open())
  try { if (($pkg.ReadToEnd()|ConvertFrom-Json).version -ne '0.3.0-rc.3'){throw 'Expected bundled rc.3'} } finally { $pkg.Dispose() }
  foreach($name in 'bootstrap.cjs','reply-components.md','vendor/ohdsh-api-facade/lib/index.js','vendor/ohdsh-api-facade/lib/puretalk.js','vendor/ohdsh-api-facade/lib/proxy.js'){
    $target=$name -replace '^vendor/','node_modules/'
    Copy-Item "scripts/local-dsh/$name" "$work/$target" -Force
    if (!$z.GetEntry($target)) {throw "Missing $target"}
    $replace[$target]=(Resolve-Path "$work/$target").Path
  }
  # Updating a Python-generated ZIP in place can leave incompatible local headers
  # for empty deflated entries. HarmonyOS minizip rejects them with -103.
  foreach ($entry in $z.Entries) {
    $name=$entry.FullName
    if ($replace.ContainsKey($name)) {
      $null=[IO.Compression.ZipFileExtensions]::CreateEntryFromFile($out,$replace[$name],$name)
    } else {
      $inputStream=$entry.Open()
      $outputStream=$out.CreateEntry($name).Open()
      try {$inputStream.CopyTo($outputStream)} finally {$outputStream.Dispose();$inputStream.Dispose()}
    }
  }
} finally {$out.Dispose();$stream.Dispose();$z.Dispose()}
node "$PSScriptRoot/check-zip.cjs" "$zip.new"
if ($LASTEXITCODE) { throw 'Kernel archive failed local header validation' }
Move-Item -LiteralPath "$zip.new" -Destination $zip -Force
& ./scripts/local-dsh/write-runtime-id.ps1 -Version '0.3.0-rc.3' -Bundle $zip
