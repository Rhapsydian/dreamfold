# Builds the test zip: dist\Dreamfold-<version>.zip, holding the Dreamfold\ add-on folder and
# INSTALL.txt (from docs\release). The version is read from Dreamfold.toc.
#
#   powershell -ExecutionPolicy Bypass -File Tools\package.ps1
#
# Entry names use forward slashes, so the zip also unpacks correctly on a Mac (Windows
# PowerShell 5.1's Compress-Archive writes backslashes).

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$addon = Join-Path $root "Dreamfold"
$toc = Join-Path $addon "Dreamfold.toc"

$line = Select-String -Path $toc -Pattern '^## Version:\s*(\S+)' | Select-Object -First 1
if (-not $line) { throw "No '## Version:' line in Dreamfold.toc" }
$version = $line.Matches[0].Groups[1].Value

$dist = Join-Path $root "dist"
New-Item -ItemType Directory -Force $dist | Out-Null
$zipPath = Join-Path $dist "Dreamfold-$version.zip"
if (Test-Path $zipPath) { Remove-Item $zipPath -Force }

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::Open($zipPath, [System.IO.Compression.ZipArchiveMode]::Create)
try {
  $count = 0
  Get-ChildItem -Recurse -File $addon | Sort-Object FullName | ForEach-Object {
    $rel = $_.FullName.Substring($addon.Length + 1).Replace('\', '/')
    [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $_.FullName, "Dreamfold/$rel") | Out-Null
    $count++
  }
  $install = Join-Path $root "docs\release\INSTALL.txt"
  [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $install, "INSTALL.txt") | Out-Null
} finally {
  $zip.Dispose()
}

$size = [Math]::Round((Get-Item $zipPath).Length / 1KB)
Write-Output "Built $zipPath ($count add-on files + INSTALL.txt, $size KB)"
