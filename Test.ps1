#requires -Version 7.2
[CmdletBinding()]
param([switch]$RustOnly)
$ErrorActionPreference = 'Stop'
$env:CARGO_PROFILE_DEV_DEBUG = '0'
$env:CARGO_INCREMENTAL = '0'
$env:PYTHONUTF8 = '1'
Push-Location "$PSScriptRoot/U"
try {
    if (!$RustOnly) {
        Push-Location ui
        try {
            npm.cmd ci --no-audit --no-fund
            if ($LASTEXITCODE) { throw 'npm ci' }
            npm.cmd run typecheck
            if ($LASTEXITCODE) { throw 'npm run typecheck' }
            npm.cmd run build
            if ($LASTEXITCODE) { throw 'npm run build' }
        } finally { Pop-Location }
    }

    # On Windows Server 2022 the NUL device discards writes even with a .txt
    # extension. Keep the embedded NUL byte, the extension and all assertions.
    # Only change the test fixture's temporary filename during cargo test.
    $path = Join-Path $PWD 'rust/crates/nekodrop-mtav1/src/transfer.rs'
    $restore = $false
    try {
        if ($IsWindows -and (Test-Path -LiteralPath $path -PathType Leaf)) {
            $original = [IO.File]::ReadAllBytes($path)
            $text = [Text.Encoding]::UTF8.GetString($original)
            $old = 'let nul_txt = dir.path().join("nul.txt");'
            $new = 'let nul_txt = dir.path().join("contains-nul.txt");'
            $pos = $text.IndexOf($old, [StringComparison]::Ordinal)
            if ($pos -ge 0) {
                $prefix = $text.Substring(0, $pos)
                if ($pos -ne $text.LastIndexOf($old, [StringComparison]::Ordinal) -or
                    $prefix -notmatch '(?s)#\[test\]\s+fn prepare_zip_populates_cat_share_text_for_single_small_utf8_txt_only\(\)\s*\{[^}]*$' -or
                    !$text.Contains('std::fs::write(&nul_txt, b"abc\0def").unwrap();')) {
                    throw 'Review upstream Windows test fixture'
                }
                $restore = $true
                [IO.File]::WriteAllBytes($path, [Text.Encoding]::UTF8.GetBytes($text.Replace($old, $new)))
                Write-Host 'Using a regular Windows file for the NUL byte test'
            }
        }
        cargo.exe test --manifest-path rust/Cargo.toml --locked --workspace --no-fail-fast
        if ($LASTEXITCODE) { throw 'Rust workspace tests' }
    } finally {
        if ($restore) { [IO.File]::WriteAllBytes($path, $original) }
    }
} finally { Pop-Location }
