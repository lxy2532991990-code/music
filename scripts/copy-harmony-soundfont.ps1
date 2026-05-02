$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$source = Join-Path $repoRoot "app\src\main\assets\piano.sf2"
$targetDir = Join-Path $repoRoot "harmony\TouchInstrument\entry\src\main\resources\rawfile"
$target = Join-Path $targetDir "piano.sf2"

if (-not (Test-Path $source)) {
    throw "Missing SoundFont: $source"
}

New-Item -ItemType Directory -Force -Path $targetDir | Out-Null
Copy-Item -Force $source $target
Write-Host "Copied SoundFont to $target"
