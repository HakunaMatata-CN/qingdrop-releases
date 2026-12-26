#requires -Version 7.2
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$version = (Get-Content ./resolved.json -Raw | ConvertFrom-Json).version
$env:CARGO_PROFILE_DEV_DEBUG = '0'
$env:CARGO_INCREMENTAL = '0'
$env:CARGO_PROFILE_RELEASE_CODEGEN_UNITS = '16'
$env:PYTHONUTF8 = '1'
Push-Location U/ui
try {
    npm.cmd ci --no-audit --no-fund
    if ($LASTEXITCODE) { throw 'npm ci' }
    npm.cmd run build
    if ($LASTEXITCODE) { throw 'npm run build' }
} finally { Pop-Location }
Push-Location U/rust
try {
    cargo.exe build --release --locked -p nekodrop-gpui -p nekodrop-engine
    if ($LASTEXITCODE) { throw 'Comparison UI compilation failed' }
} finally { Pop-Location }
New-Item -Path compare-stage -ItemType Directory -Force | Out-Null
Copy-Item U/rust/target/release/nekodrop-gpui.exe compare-stage/nekodrop-gpui.exe
& ./Test-Compare.ps1 -SkipCargoTests
& ./CompareCheck.ps1 -Version $version
