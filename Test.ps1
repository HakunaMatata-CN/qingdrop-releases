#requires -Version 7.2
$ErrorActionPreference='Stop'
Set-Location "$PSScriptRoot/U"
$env:CARGO_PROFILE_DEV_DEBUG='0'
$env:CARGO_INCREMENTAL='0'
$env:PYTHONUTF8='1'
Push-Location ui
try {
    npm.cmd ci --no-audit --no-fund
    if ($LASTEXITCODE) { throw 'npm ci' }
    npm.cmd run build
    if ($LASTEXITCODE) { throw 'npm run build' }
} finally { Pop-Location }
cargo test --manifest-path rust/Cargo.toml --locked --workspace
if ($LASTEXITCODE) { throw 'Workspace tests' }
Set-Location $PSScriptRoot
python -c "import Prepare as p; p.apply('compare.patch',p.EXTRA); p.git('diff','--cached','--check')"
if ($LASTEXITCODE) { throw 'Comparison UI patch' }
cargo test --manifest-path U/rust/Cargo.toml --locked -p nekodrop-gpui -p nekodrop-win-shell
if ($LASTEXITCODE) { throw 'Comparison frontend and shared mutex tests' }
