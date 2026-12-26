#requires -Version 7.2
# Windows CI checks. Never run the official client or an installer.
[CmdletBinding()]
param(
    [string] $SourceRoot = (Join-Path $PSScriptRoot 'U'),
    [string] $ClientPath,
    [switch] $SkipCargoTests
)
$ErrorActionPreference = 'Stop'
if (!$IsWindows -or ![Environment]::Is64BitProcess) { throw 'Windows x64 required' }
$SourceRoot = (Resolve-Path -LiteralPath $SourceRoot).Path
$manifest = Join-Path $SourceRoot 'rust/Cargo.toml'
if (!$SkipCargoTests) {
    & cargo.exe test --manifest-path $manifest --locked -p nekodrop-gpui -p nekodrop-win-shell
    if ($LASTEXITCODE) { throw "Comparison unit tests failed ($LASTEXITCODE)" }
}
if (!$ClientPath) {
    $ClientPath = Join-Path $PSScriptRoot 'compare-stage/nekodrop-gpui.exe'
    if (!(Test-Path -LiteralPath $ClientPath -PathType Leaf)) {
        $ClientPath = Join-Path $SourceRoot 'rust/target/release/nekodrop-gpui.exe'
    }
}
$theme = Join-Path $SourceRoot 'app/client/Themes/qingdrop.nekotheme'
$pack = Get-Content -Raw -LiteralPath $theme | ConvertFrom-Json
$version = [string]$pack.version
if ($version -notmatch '^\d+\.\d+\.\d+$') { throw 'Expected a stable version number' }
$resource = (Get-Item -LiteralPath $ClientPath).VersionInfo
if ($resource.ProductName -cne '轻传 QingDrop' -or $resource.OriginalFilename -cne 'nekodrop-gpui.exe' -or
    $resource.ProductVersion -cne $version) { throw 'Expected the matching comparison build' }

$dir = Join-Path ([IO.Path]::GetTempPath()) ('QingDrop host check ' + [guid]::NewGuid().ToString('N'))
$testExe = Join-Path $dir 'nekodrop-gpui.exe'
$fixture = Join-Path $dir 'nekodrop.exe'
function Invoke-CompareProbe([string[]]$Parameters, [int]$Expected = 0) {
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $testExe
    $start.WorkingDirectory = $dir
    $start.UseShellExecute = $false
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    foreach ($arg in $Parameters) { $start.ArgumentList.Add($arg) }
    $p = [Diagnostics.Process]::Start($start)
    try {
        $stdout = $p.StandardOutput.ReadToEndAsync()
        $stderr = $p.StandardError.ReadToEndAsync()
        if (!$p.WaitForExit(60000)) { throw "Probe timed out $Parameters" }
        $reply = $stdout.GetAwaiter().GetResult()
        $detail = $stderr.GetAwaiter().GetResult()
        if ($p.ExitCode -ne $Expected) { throw "Expected $Expected for $Parameters, got $($p.ExitCode) $detail $reply" }
        Write-Host "PASS $Parameters (exit $Expected)"
        return $reply.Trim()
    } finally { $p.Dispose() }
}

# Generate inert version-resource fixtures using the Windows .NET Framework compiler.
# Only read their VERSIONINFO blocks. Do not launch the fixtures.
function New-VersionFixture([string]$Product, [string]$Release) {
    $csc = Join-Path $env:SystemRoot 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
    $src = Join-Path $dir 'metadata.cs'
    @"
using System.Reflection;
[assembly: AssemblyProduct("$Product")]
[assembly: AssemblyFileVersion("$version.0")]
[assembly: AssemblyInformationalVersion("$Release")]
class VersionFixture { public static int Main() { return 98; } }
"@ | Set-Content -LiteralPath $src -Encoding utf8BOM
    & $csc /nologo /target:winexe "/out:$fixture" $src
    if ($LASTEXITCODE) { throw 'Could not build the version fixture' }
    $v = [Diagnostics.FileVersionInfo]::GetVersionInfo($fixture)
    if ($v.ProductName -cne $Product -or $v.ProductVersion -cne $Release -or
        $v.OriginalFilename -cne 'nekodrop.exe') { throw 'Invalid resource fixture' }
}

New-Item -ItemType Directory -Path $dir | Out-Null
try {
    Copy-Item -LiteralPath $ClientPath -Destination $testExe
    # Transport selftests launch the matching engine. It is NOT installed by the comparison package.
    Copy-Item -LiteralPath (Join-Path $SourceRoot 'rust/target/release/nekodrop-engine.exe') -Destination $dir
    $available = (Invoke-CompareProbe -Parameters @('--list-selftests')) -split '\r?\n'
    if ($available.Count -lt 30 -or '--theme-selftest' -notin $available -or
        '--tray-glyph-selftest' -notin $available) { throw 'Unexpected self-test inventory' }
    $answer = Invoke-CompareProbe -Parameters @('--validate-theme', $theme)
    if ($answer -cne ('"{0}" v{1}' -f $pack.id, $pack.schemaVersion)) { throw "Invalid theme $answer" }
    foreach ($check in $available) {
        if ($check -cnotmatch '^--[a-z0-9-]+-selftest$') { throw 'Unexpected client test flag' }
        Invoke-CompareProbe -Parameters @($check) | Out-Null
    }
    Invoke-CompareProbe -Parameters @('--check-compare-host') -Expected 1 | Out-Null
    foreach ($case in @(
        @{ Product='QingDrop'; Release=$version; Expected=1 },
        @{ Product='nekodrop'; Release="$version-preview"; Expected=1 },
        @{ Product='nekodrop'; Release='0.0.0'; Expected=1 },
        @{ Product='nekodrop'; Release=$version; Expected=0 }
    )) {
        New-VersionFixture -Product $case.Product -Release $case.Release
        $before = (Get-FileHash -LiteralPath $fixture -Algorithm SHA256).Hash
        Invoke-CompareProbe -Parameters @('--check-compare-host') -Expected $case.Expected | Out-Null
        if ((Get-FileHash -LiteralPath $fixture -Algorithm SHA256).Hash -ne $before) {
            throw 'Host changed during preflight'
        }
    }
} finally {
    Remove-Item -LiteralPath $dir -Recurse -Force
}
