#requires -Version 7.2
# Run with pwsh ./CompareCheck.ps1 -Version 3.6.5 [-Preflight].
# Only the isolated test installer runs. No real setup, host or client is launched.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version,
    [switch]$Preflight
)
$ErrorActionPreference = 'Stop'
if (!$IsWindows -or ![Environment]::Is64BitProcess) { throw 'Use 64-bit Windows PowerShell 7.' }
$root = $PSScriptRoot
$compiler = @(
    "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
    "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
    (Get-Command ISCC.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source)
) | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) } | Select-Object -First 1
if (!$compiler) { throw 'Install Inno Setup 6.3 or later.' }
foreach ($file in 'Compare.iss','QingDrop.ico','LICENSE','GPUI.md') {
    if (!(Test-Path -LiteralPath (Join-Path $root $file) -PathType Leaf)) { throw "Missing $file" }
}
$id = [guid]::NewGuid().ToString('N')
$sandbox = Join-Path ([IO.Path]::GetTempPath()) "QingDropCheck-$id"
if ($sandbox -match "['{};]") { throw 'Use a simple local TEMP directory for Inno Setup fixtures.' }
$mock = "HKCU:\Software\QingDropCompareTest-$id"
$registration = "$mock\Host"
$hostDir = Join-Path $sandbox 'host'
$hostExe = Join-Path $hostDir 'nekodrop.exe'
$target = Join-Path $hostDir 'nekodrop-gpui.exe'
$maintenance = Join-Path $sandbox 'maintenance'
$link = Join-Path $sandbox 'links\轻传（对照测试）.lnk'
$fixture = Join-Path $sandbox 'fixture.exe'
$outputName = "QingDrop_Compare_Windows_$Version.exe"
$compiled = Join-Path $sandbox $outputName
if ((Test-Path -LiteralPath $sandbox) -or (Test-Path -LiteralPath $mock)) { throw 'Fixture collision' }

function New-TestImage([string]$Path, [string]$FileVersion) {
    # ISCC writes a real Win32 version resource. This inert image never runs.
    $spec = Join-Path $sandbox 'image.iss'
    @"
[Setup]
AppName=QingDrop Fixture Image
AppVersion=$FileVersion
VersionInfoVersion=$FileVersion.0
OutputDir=$([IO.Path]::GetDirectoryName($Path))
OutputBaseFilename=$([IO.Path]::GetFileNameWithoutExtension($Path))
CreateAppDir=no
CreateUninstallRegKey=no
Uninstallable=no
PrivilegesRequired=lowest
[Code]
function InitializeSetup(): Boolean;
begin
  Result := False;
end;
"@ | Set-Content -LiteralPath $spec -Encoding utf8BOM
    & $compiler /Q $spec
    if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $Path -PathType Leaf)) { throw 'Fixture image build failed' }
}
function Get-ImageHash([string]$Path) {
    return (Get-FileHash -Algorithm SHA256 -LiteralPath $Path).Hash
}
function Compile-Setup([switch]$Isolated) {
    $options = @('/Qp', "/O$sandbox", "/DAppVersion=$Version", "/DClientSHA=$clientHash", "/DClientSource=$client")
    if (Test-Path -LiteralPath "$root\U\installer\ChineseSimplified.isl" -PathType Leaf) {
        $options += "/DChineseMessages=$root\U\installer\ChineseSimplified.isl"
    }
    if ($Isolated) {
        $options += @("/DCompareFixture=$id", "/DFixtureRoot=$sandbox")
    }
    & $compiler @options "$root\Compare.iss"
    if ($LASTEXITCODE -ne 0) { throw "ISCC failed ($LASTEXITCODE)" }
}
function Invoke-Fixture([string]$Case, [switch]$Reject, [switch]$Uninstall) {
    $program = if ($Uninstall) { Join-Path $maintenance 'unins000.exe' } else { $fixture }
    $logFile = Join-Path $sandbox "$Case.log"
    $marker = Join-Path $sandbox 'rejected.txt'
    if (Test-Path -LiteralPath $marker) { Remove-Item -LiteralPath $marker }
    $process = Start-Process -FilePath $program -ArgumentList @(
        '/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART','/SP-',('/LOG="{0}"' -f $logFile)
    ) -Wait -PassThru
    if ($Reject) {
        if ($process.ExitCode -eq 0 -or !(Test-Path -LiteralPath $marker -PathType Leaf)) {
            throw "Missing expected refusal ($Case)"
        }
    } elseif ($process.ExitCode -ne 0) {
        if (Test-Path -LiteralPath $logFile) { Get-Content -LiteralPath $logFile -Tail 30 | Write-Host }
        throw "Fixture $Case failed ($($process.ExitCode))"
    }
    Write-Host "PASS $Case"
}
function Assert-HostUnchanged {
    foreach ($file in $baseline.Keys) {
        if ((Get-ImageHash (Join-Path $hostDir $file)) -ne $baseline[$file]) { throw "Changed host file $file" }
    }
    foreach ($field in $values.Keys) {
        if ((Get-ItemPropertyValue -LiteralPath $registration -Name $field) -cne $values[$field]) {
            throw "Changed host metadata $field"
        }
    }
}
function Assert-CleanUninstall {
    foreach ($path in $link,$maintenance,"$mock\Owner") {
        if (Test-Path -LiteralPath $path) { throw "Fixture left comparison state at $path" }
    }
    Assert-HostUnchanged
}

New-Item -ItemType Directory -Path $sandbox | Out-Null
try {
    New-Item -ItemType Directory -Path $hostDir,"$sandbox\links" | Out-Null
    $client = Join-Path $root 'compare-stage\nekodrop-gpui.exe'
    if ($Preflight) {
        $client = Join-Path $sandbox 'nekodrop-gpui.exe'
        New-TestImage $client $Version
    } else {
        $v = (Get-Item -LiteralPath $client).VersionInfo
        if ($v.ProductVersion -notin @($Version,"$Version.0") -or
            "$($v.FileMajorPart).$($v.FileMinorPart).$($v.FileBuildPart).$($v.FilePrivatePart)" -ne "$Version.0") {
            throw 'Staged comparison client has the wrong version'
        }
    }
    $clientHash = Get-ImageHash $client
    Compile-Setup
    Compile-Setup -Isolated
    if (!(Test-Path -LiteralPath $compiled -PathType Leaf) -or !(Test-Path -LiteralPath $fixture -PathType Leaf)) {
        throw 'Expected both installer builds in the temporary directory'
    }
    Invoke-Fixture 'missing-host' -Reject
    New-Item -Path $mock | Out-Null
    New-Item -Path $registration | Out-Null
    $values = @{
        DisplayName = "nekodrop 版本 $Version"
        DisplayVersion = $Version
        Publisher = 'nekodrop project'
        InstallLocation = "$hostDir\"
    }
    foreach ($field in $values.Keys) {
        New-ItemProperty -LiteralPath $registration -Name $field -Value $values[$field] -PropertyType String | Out-Null
    }
    New-TestImage $hostExe $Version
    Set-Content -LiteralPath "$hostDir\nekodrop-engine.exe" -Value 'inert fixture' -Encoding ascii
    Set-Content -LiteralPath "$hostDir\modules.json" -Value '{"modules":["radar"]}' -Encoding ascii
    $baseline = @{}
    foreach ($file in Get-ChildItem -LiteralPath $hostDir -File) { $baseline[$file.Name] = Get-ImageHash $file.FullName }

    Set-ItemProperty -LiteralPath $registration -Name DisplayName -Value "轻传 QingDrop $Version"
    Invoke-Fixture 'full-qingdrop' -Reject
    Set-ItemProperty -LiteralPath $registration -Name DisplayName -Value $values.DisplayName
    Set-ItemProperty -LiteralPath $registration -Name DisplayVersion -Value '0.0.0-incompatible'
    Invoke-Fixture 'wrong-registry-version' -Reject
    Set-ItemProperty -LiteralPath $registration -Name DisplayVersion -Value $Version
    Move-Item -LiteralPath $hostExe -Destination "$sandbox\original.exe"
    $wrongVersion = if ($Version -eq '99.42.23') { '99.42.24' } else { '99.42.23' }
    New-TestImage $hostExe $wrongVersion
    Invoke-Fixture 'wrong-image-version' -Reject
    Remove-Item -LiteralPath $hostExe
    Move-Item -LiteralPath "$sandbox\original.exe" -Destination $hostExe
    Set-Content -LiteralPath $target -Value 'unknown existing file' -Encoding ascii
    $unknownHash = Get-ImageHash $target
    Invoke-Fixture 'unknown-file' -Reject
    if ((Get-ImageHash $target) -ne $unknownHash) { throw 'Overwrote an existing file' }
    Remove-Item -LiteralPath $target
    Assert-CleanUninstall
    Invoke-Fixture 'side-by-side'
    if ((Get-ImageHash $target) -ne $clientHash -or !(Test-Path -LiteralPath $link -PathType Leaf)) {
        throw 'Comparison frontend or shortcut missing'
    }
    Assert-HostUnchanged
    Invoke-Fixture 'existing-comparison' -Reject
    (Get-Item -LiteralPath $target).IsReadOnly = $true
    $blocked = Start-Process -FilePath "$maintenance\unins000.exe" -ArgumentList '/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART' -Wait -PassThru
    if (!(Test-Path -LiteralPath "$maintenance\unins000.exe") -or !(Test-Path -LiteralPath $target) -or !(Test-Path -LiteralPath "$mock\Owner")) {
        throw 'Read-only payload must keep its uninstall entry'
    }
    (Get-Item -LiteralPath $target).IsReadOnly = $false
    Write-Host 'PASS readonly-retry'
    Invoke-Fixture 'remove-only-owned-client' -Uninstall
    if (Test-Path -LiteralPath $target) { throw 'Owned comparison client was not removed' }
    Assert-CleanUninstall
    Set-ItemProperty -LiteralPath $registration -Name DisplayName -Value "nekodrop version $Version"
    $values.DisplayName = "nekodrop version $Version"
    Invoke-Fixture 'english-display-name'
    Set-Content -LiteralPath $target -Value 'unrelated replacement' -Encoding ascii
    $replacementHash = Get-ImageHash $target
    Invoke-Fixture 'preserve-replacement' -Uninstall
    if ((Get-ImageHash $target) -ne $replacementHash) { throw 'Uninstaller touched an unrelated replacement' }
    Assert-CleanUninstall
    if ($Preflight) {
        Write-Host 'Preflight passed. No distributable was written.'
    } else {
        $out = New-Item -ItemType Directory -Path "$root\out" -Force
        $dest = Join-Path $out.FullName $outputName
        Copy-Item -LiteralPath $compiled -Destination $dest -Force
        $sha = (Get-ImageHash $compiled).ToLowerInvariant()
        if ((Get-ImageHash $dest) -ne $sha) { throw 'Installer copy mismatch' }
        Set-Content -LiteralPath "$dest.sha256" -Value "$sha  $outputName" -Encoding ascii
        Write-Host "PASS $outputName $sha"
    }
} finally {
    if (Test-Path -LiteralPath $mock) { Remove-Item -LiteralPath $mock -Recurse -Force }
    if (Test-Path -LiteralPath $sandbox) { Remove-Item -LiteralPath $sandbox -Recurse -Force }
}
