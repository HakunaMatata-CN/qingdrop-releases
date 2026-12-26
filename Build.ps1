#requires -Version 7.2
# QingDrop Windows test build. Run with pwsh -NoProfile -File ./Build.ps1
# after applying the UI changes to the pinned NekoDrop checkout in U/.
# No release, signing request, installer execution or machine-wide tool setup.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$release = Get-Content "$PSScriptRoot/resolved.json" -Raw | ConvertFrom-Json
$version = $release.version
$upstream = $release.sha
$root = Join-Path $PSScriptRoot 'U'
$out = Join-Path $PSScriptRoot 'out'
$theme = 'app/client/Themes/qingdrop.nekotheme'
$name = "QingDrop_Windows_$version.exe"
$setup = "build/nekodrop-$version-setup.exe"
$ci = $env:GITHUB_ACTIONS -eq 'true' -and $env:GITHUB_RUN_ID
if (!$IsWindows -or ![Environment]::Is64BitProcess) { throw 'Use 64-bit PowerShell 7 on Windows x64.' }

function Assert-BuildFile([string]$Path) {
    if (!(Test-Path -LiteralPath $Path -PathType Leaf) -or (Get-Item -LiteralPath $Path).Length -eq 0) {
        throw "Missing or empty build input/output: $Path"
    }
}
function Assert-BuildExit([string]$Step) {
    if ($LASTEXITCODE -ne 0) { throw "$Step exited with code $LASTEXITCODE" }
}
# A Windows GUI process can return immediately to an interactive shell. Wait
# explicitly, capture the test's output, and fail if it hangs or exits nonzero.
function Invoke-ClientCheck([string[]]$Parameters) {
    $info = [System.Diagnostics.ProcessStartInfo]::new()
    $info.FileName = Join-Path $root 'build/stage/nekodrop.exe'
    $info.WorkingDirectory = $root
    $info.UseShellExecute = $false
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    foreach ($item in $Parameters) { $info.ArgumentList.Add($item) }
    $proc = [System.Diagnostics.Process]::Start($info)
    try {
        $stdout = $proc.StandardOutput.ReadToEndAsync()
        $stderr = $proc.StandardError.ReadToEndAsync()
        if (!$proc.WaitForExit(180000)) {
            $proc.Kill($true)
            throw "Client check timed out: $Parameters"
        }
        $reply = $stdout.GetAwaiter().GetResult()
        $errorText = $stderr.GetAwaiter().GetResult()
        if ($proc.ExitCode -ne 0) { throw "Client check failed ($($proc.ExitCode)) $Parameters $errorText $reply" }
        Write-Host "PASS $Parameters"
        return $reply
    } finally { $proc.Dispose() }
}

Push-Location -LiteralPath $root
try {
    foreach ($cmd in 'cargo.exe','rustup.exe','git.exe','node.exe','npm.cmd','python.exe','powershell.exe') {
        Get-Command -Name $cmd -CommandType Application -ErrorAction Stop | Out-Null
    }
    $iscc = @("${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
        "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
        (Get-Command ISCC.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source)) |
        Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) } | Select-Object -First 1
    if (!$iscc) { throw 'Inno Setup 6 is required. A fallback ZIP is not a Windows installer.' }
    $targets = @(rustup.exe target list --installed)
    Assert-BuildExit 'Rust target discovery'
    foreach ($target in 'x86_64-pc-windows-msvc','i686-pc-windows-msvc') {
        if ($target -notin $targets) { throw "Missing Rust target $target" }
    }
    if ($env:CARGO_TARGET_DIR) { throw 'Unset CARGO_TARGET_DIR. Upstream packaging uses per-workspace target directories.' }
    if (Test-Path -LiteralPath '.git') {
        $head = git.exe rev-parse HEAD
        Assert-BuildExit 'git rev-parse'
        if ($head -ne $upstream) { throw "Expected upstream $upstream, got $head" }
    }
    foreach ($file in @($theme,'app/assets/nekodrop.ico','app/assets/logo150.png','installer/nekodrop.iss',
        'scripts/fetch-deps.ps1','scripts/build-appleid.ps1','scripts/build-installer.ps1',
        'scripts/build-rust-client.ps1','rust/Cargo.lock','ui/package-lock.json','app/client/Locales/en.json')) {
        Assert-BuildFile $file
    }
    $iss = Get-Content -Raw -LiteralPath installer/nekodrop.iss
    $core = Get-Content -Raw -LiteralPath rust/crates/nekodrop-core/src/platform_hooks.rs
    if (!$iss.Contains('#define AppVersion "' + $version + '"') -or
        !$core.Contains('pub const APP_VERSION: &str = "' + $version + '";')) { throw 'Upstream version mismatch' }
    $pack = Get-Content -Raw -LiteralPath $theme | ConvertFrom-Json
    if (!$pack.id -or $pack.version -ne $version) { throw 'Unexpected QingDrop theme version' }
    $env:CARGO_PROFILE_DEV_DEBUG = '0'
    $env:CARGO_INCREMENTAL = '0'
    $env:CARGO_PROFILE_RELEASE_CODEGEN_UNITS = '16'
    $env:PYTHONUTF8 = '1'
    # Resolve pinned radio sources, firmware, WDK, Winlibs and WirDrop.
    & ./scripts/fetch-deps.ps1
    Assert-BuildFile 'third_party/WirDrop/Cargo.toml'
    Assert-BuildFile 'third_party/winlibs/mingw64/bin/gcc.exe'

    if ($ci) {
        # As in upstream CI, build the two architecture sets before entering
        # the native packaging script (which configures the x64 C++ linker).
        Push-Location ui
        try {
            npm.cmd ci --no-audit --no-fund
            Assert-BuildExit 'npm ci'
            npm.cmd run typecheck
            Assert-BuildExit 'UI type check'
            npm.cmd run build
            Assert-BuildExit 'Reference UI'
        } finally { Pop-Location }
        & ./scripts/build-appleid.ps1 -Phase All -Stage (Join-Path $root 'build/ci-apple')
        & ./scripts/build-rust-client.ps1
        $clientDir = New-Item -Path 'build/ci-client' -ItemType Directory -Force
        foreach ($part in 'gpui','mcp','engine','plugin-host','huaweishare','flclash-shim') {
            $binary = "rust/target/release/nekodrop-$part.exe"
            Assert-BuildFile $binary
            Copy-Item -LiteralPath $binary -Destination $clientDir.FullName -Force
        }
    }
    # The normal local route builds the UI, both Apple helpers and all six
    # Rust binaries internally. -CiRust only consumes this run's own outputs.
    $started = [DateTime]::UtcNow
    & ./scripts/build-installer.ps1 -ClientBackend rust -CiRust:$ci
    Assert-BuildFile $setup
    if ((Get-Item -LiteralPath $setup).LastWriteTimeUtc -lt $started.AddSeconds(-2)) { throw 'Stale installer' }
    $handle = [IO.BinaryReader]::new([IO.File]::OpenRead((Resolve-Path -LiteralPath $setup).Path))
    try {
        if ($handle.ReadUInt16() -ne 0x5a4d) { throw 'Missing MZ header' }
        $handle.BaseStream.Position = 60
        $offset = $handle.ReadUInt32()
        $handle.BaseStream.Position = $offset
        if ($handle.ReadUInt32() -ne 0x4550) { throw 'Missing PE header' }
    } finally { $handle.Dispose() }

    $required = @(
        'nekodrop.exe','nekodrop-engine.exe','nekodrop-mcp.exe','nekodrop-plugin-host.exe',
        'nekodrop-huaweishare.exe','nekodrop-flclash-link.exe','nekodrop-shell.dll',
        'appleid/appleid.exe','appleid/appleid-anisette.exe','appleid/LICENSE',
        'appleid-plus/appleid-plus.exe','appleid-plus/appleid-anisette.exe','appleid-plus/apple_root_ca.der','appleid-plus/LICENSE',
        'awdl/awdld.exe','awdl/wintun.dll','driver/winawdl_regproxy.dll','driver/winawdl_regproxy.inf',
        'driver/nekodrop_winusb.inf','shell/nekodrop-shell.msix','shell/signtool.exe','tap-windows.exe',
        'radio/nekodrop-radio.exe','radio/nekodrop-radio-rtl.exe','radio/nekodrop-radio-rtw89.exe',
        'radio/nekodrop-radio-iwm.exe','radio/nekodrop-radio-qca.exe','radio/nekodrop-radio-mt.exe','radio/nekodrop-radio-mtk.exe',
        'install.ps1','uninstall.ps1','setup-tap.ps1','restore.ps1','report.ps1','appleid-plus-trust.ps1',
        'licenses/nekodrop-GPL-2.0.txt','licenses/GPUI.md','licenses/GPUI-dependencies.csv',
        'licenses/GPUI-LICENSE-APACHE.txt','HuaweiShare-LICENSE.txt','HuaweiShare-NOTICE.md'
    )
    foreach ($part in $required) { Assert-BuildFile "build/stage/$part" }
    $app = Get-Item -LiteralPath 'build/stage/nekodrop.exe'
    if ($app.VersionInfo.ProductVersion -notin @($version, "$version.0")) {
        throw "Incorrect application version: $($app.VersionInfo.ProductVersion)"
    }

    $testList = Invoke-ClientCheck -Parameters @('--list-selftests')
    $tests = @($testList -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if ($tests.Count -lt 30 -or @($tests | Sort-Object -Unique).Count -ne $tests.Count -or
        '--localization-selftest' -notin $tests -or '--theme-selftest' -notin $tests) {
        throw "Expected at least 30 distinct v$version client checks. Received $testList"
    }
    foreach ($testName in $tests) {
        if ($testName -cnotmatch '^--[a-z0-9-]+-selftest$') { throw "Invalid test name: $testName" }
        Invoke-ClientCheck -Parameters @($testName) | Out-Null
    }
    $result = Invoke-ClientCheck -Parameters @('--validate-theme',(Resolve-Path -LiteralPath $theme).Path)
    $expectedTheme = '"{0}" v{1}' -f $pack.id,$pack.schemaVersion
    if ($result.Trim() -cne $expectedTheme) { throw "Unexpected theme validation: $result" }
    # Independent debug workspace tests include the English string export,
    # all embedded translations, theme rendering helpers and updater checks.
    if (!$ci) {
        cargo.exe test --manifest-path rust/Cargo.toml --locked --workspace
        Assert-BuildExit 'Rust workspace tests'
    }

    New-Item -ItemType Directory -Path $out -Force | Out-Null
    $target = Join-Path $out $name
    $digest = (Get-FileHash -LiteralPath $setup -Algorithm SHA256).Hash.ToLowerInvariant()
    Copy-Item -LiteralPath $setup -Destination $target -Force
    if ((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -ne $digest) { throw 'Installer copy mismatch' }
    Set-Content -LiteralPath "$target.sha256" -Value "$digest  $name" -Encoding ascii
    Write-Host "PASS $name ($digest). No signing or publishing performed."
} finally { Pop-Location }
