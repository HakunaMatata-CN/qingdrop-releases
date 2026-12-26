#requires -Version 7.2
# Run with pwsh ./DesktopCheck.ps1 after Prepare.py Test. Only the isolated
# fixture and its matching uninstaller run. All mock payloads are inert.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if (!$IsWindows -or ![Environment]::Is64BitProcess) { throw 'Use 64-bit PowerShell 7 on Windows.' }
$compiler = @(
    "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
    "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
    (Get-Command ISCC.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source)
) | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) } | Select-Object -First 1
if (!$compiler) { throw 'Install Inno Setup 6.3 or later.' }
$source = Join-Path $PSScriptRoot 'U\installer\nekodrop.iss'
# Early PowerShell validation, repeated by the upstream build on the staged files.
foreach ($script in 'install.ps1','uninstall.ps1','restore.ps1','report.ps1') {
    $path = Join-Path $PSScriptRoot "U\installer\$script"
    & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $path -SelfTest
    if ($LASTEXITCODE) { throw "Installer self-test failed for $script" }
}
$scriptText = [IO.File]::ReadAllText($source)
$stage = Join-Path $PSScriptRoot 'U\build\stage'
$id = [guid]::NewGuid().ToString('N')
$sandbox = Join-Path ([IO.Path]::GetTempPath()) "QingDropTest-$id"
if ($sandbox -match "['{};\[\]]") { throw 'Use a simple local TEMP directory for the Inno fixture.' }
$mock = "HKCU:\Software\QingDropTest-$id"
$registration = "$mock\Host"
$service = "$mock\Service"
$owner = "$mock\Owner"
$original = Join-Path $sandbox 'nekodrop'
$desktop = Join-Path $sandbox 'QingDropDesktop'
$fixture = Join-Path $sandbox 'fixture.exe'
$uninstaller = Join-Path $desktop 'unins000.exe'
$originalImage = '"{0}\nekodrop-engine.exe" service' -f $original
$desktopImage = '"{0}\nekodrop-engine.exe" service' -f $desktop
foreach ($path in $mock,$sandbox,$stage) {
    if (Test-Path -LiteralPath $path) { throw "Expected an unused test path: $path" }
}
foreach ($dir in "$PSScriptRoot\U","$PSScriptRoot\U\build") {
    if ((Test-Path -LiteralPath $dir) -and ((Get-Item -LiteralPath $dir -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Unexpected build path: $dir"
    }
}

function Assert-File([string]$Path, [string]$Contents) {
    if (!(Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Missing fixture file: $Path" }
    if ($PSBoundParameters.ContainsKey('Contents') -and [IO.File]::ReadAllText($Path) -cne $Contents) {
        throw "Unexpected fixture contents: $Path"
    }
}
function Assert-Absent([string]$Path) {
    if (Test-Path -LiteralPath $Path) { throw "Unexpected fixture state at $Path" }
}
function Assert-Image([string]$Expected) {
    $actual = Get-ItemPropertyValue -LiteralPath $service -Name ImagePath
    if ($actual -ine $Expected) { throw "Unexpected service image: $actual" }
}
function Set-Original([string]$Release) {
    [IO.Directory]::CreateDirectory($original) | Out-Null
    foreach ($key in $registration,$service) {
        if (!(Test-Path -LiteralPath $key)) { New-Item -Path $key | Out-Null }
    }
    $script:fields = @{
        DisplayName = "nekodrop version $Release"
        DisplayVersion = $Release
        Publisher = 'nekodrop project'
        InstallLocation = "$original\"
    }
    foreach ($field in $fields.Keys) {
        New-ItemProperty -LiteralPath $registration -Name $field -Value $fields[$field] -PropertyType String -Force | Out-Null
    }
    $script:hostFiles = @{
        'nekodrop.exe' = "original client $Release"
        'nekodrop-engine.exe' = "original engine $Release"
        'modules.json' = '{"modules":["radar","localsend"]}'
        'original.txt' = "user fixture $id"
    }
    foreach ($file in $hostFiles.Keys) { [IO.File]::WriteAllText("$original\$file", $hostFiles[$file]) }
    New-ItemProperty -LiteralPath $service -Name ImagePath -Value $originalImage -PropertyType String -Force | Out-Null
}
function Assert-Original {
    Assert-Image $originalImage
    foreach ($field in $fields.Keys) {
        if ((Get-ItemPropertyValue -LiteralPath $registration -Name $field) -cne $fields[$field]) {
            throw "Changed original registration: $field"
        }
    }
    foreach ($file in $hostFiles.Keys) { Assert-File "$original\$file" $hostFiles[$file] }
    if (@(Get-ChildItem -LiteralPath $original -Force).Count -ne $hostFiles.Count) { throw 'Wrote into the original installation' }
}
function Invoke-Fixture([string]$Case, [switch]$Uninstall) {
    $program = if ($Uninstall) { $uninstaller } else { $fixture }
    Assert-File $program
    $arguments = @('/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART','/SP-',('/LOG="{0}\{1}.log"' -f $sandbox,$Case))
    if (!$Uninstall) { $arguments += '/TASKS=mcp' }
    $result = Start-Process -FilePath $program -ArgumentList $arguments -PassThru -Wait
    if ($result.ExitCode -ne 0) {
        Get-Content "$sandbox\$Case.log" -Tail 20 -ErrorAction SilentlyContinue
        throw "$Case failed with exit code $($result.ExitCode)"
    }
    if ($Uninstall) {
        foreach ($item in $owner,$uninstaller,"$desktop\nekodrop-gpui.exe","$desktop\qingdrop-engine.exe","$desktop\ordinary.txt") {
            Assert-Absent $item
        }
    }
}
function Assert-Desktop([switch]$Platform) {
    Assert-File $uninstaller
    Assert-File "$desktop\nekodrop-gpui.exe" 'fixture nekodrop.exe'
    Assert-File "$desktop\qingdrop-engine.exe" 'fixture nekodrop-engine.exe'
    Assert-File "$desktop\ordinary.txt" 'fixture ordinary.txt'
    Assert-File "$desktop\modules.json"
    Assert-File "$desktop\report.cmd"
    Assert-File "$desktop\report.ps1"
    Assert-File "$desktop\nekodrop-mcp.exe"
    foreach ($file in 'nekodrop.exe','install.ps1','shell\test.txt','nekodrop-shell.dll','tap-windows.exe') {
        Assert-Absent "$desktop\$file"
    }
    if ((Get-ItemPropertyValue -LiteralPath $owner -Name Path) -ine $desktop) { throw 'Incorrect desktop owner' }
    if ($Platform) {
        Assert-File "$desktop\nekodrop-engine.exe" 'fixture nekodrop-engine.exe'
        Assert-File "$desktop\driver\test.txt" 'fixture driver\test.txt'
    } else {
        foreach ($file in 'nekodrop-engine.exe','driver\test.txt','radio\test.txt','awdl\test.txt','tap-windows.exe') {
            Assert-Absent "$desktop\$file"
        }
    }
}
function Reset-Case {
    foreach ($path in $service,$registration,$original,$desktop) {
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Recurse -Force }
    }
}

New-Item -ItemType Directory -Path $sandbox | Out-Null
$stageCreated = $false
$mockCreated = $false
try {
    New-Item -ItemType Directory -Path $stage | Out-Null
    $stageCreated = $true
    foreach ($file in @(
        'install.ps1','uninstall.ps1','nekodrop.exe','nekodrop-engine.exe','nekodrop-mcp.exe','nekodrop-shell.dll',
        'shell\test.txt','driver\test.txt','radio\test.txt','awdl\test.txt','tap-windows.exe','setup-tap.ps1',
        'restore.ps1','restore.cmd','report.ps1','report.cmd','appleid-plus-trust.ps1','ordinary.txt'
    )) {
        $path = Join-Path $stage $file
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path)) | Out-Null
        $contents = switch ([IO.Path]::GetExtension($file)) {
            '.ps1' { "throw 'Mock payload must not run'" }
            '.cmd' { '@exit /b 191' }
            default { "fixture $file" }
        }
        [IO.File]::WriteAllText($path, $contents)
    }

    # Compile the shipping branch for syntax and source coverage only.
    & $compiler /Q "/O$sandbox" /Fcompile-only $source
    if ($LASTEXITCODE -ne 0) { throw 'Production branch failed to compile with mock files' }
    Assert-File "$sandbox\compile-only.exe"
    Remove-Item -LiteralPath "$sandbox\compile-only.exe"
    foreach ($required in '#ifdef Fixture','AppId=QingDropTest-{#Fixture}','PrivilegesRequired=lowest',
             'CreateUninstallRegKey=no','FixtureRoot + "\QingDropDesktop"','Hive = HKCU64;') {
        if (!$scriptText.Contains($required)) { throw "Missing installer isolation marker: $required" }
    }
    Assert-Absent $fixture
    & $compiler /Q "/DFixture=$id" "/DFixtureRoot=$sandbox" "/O$sandbox" /Ffixture $source
    if ($LASTEXITCODE -ne 0) { throw 'Fixture failed to compile' }
    Assert-File $fixture
    New-Item -Path $mock | Out-Null
    $mockCreated = $true

    Set-Original '3.6.8'
    Invoke-Fixture 'original-first'
    Assert-Desktop
    Assert-Original
    $sharedModules = '{"modules":["localsend","mta"]}'
    [IO.File]::WriteAllText("$desktop\modules.json", $sharedModules)
    Set-Original '9.1.2'
    [IO.File]::WriteAllText("$desktop\ordinary.txt", 'older client file')
    Invoke-Fixture 'original-updated'
    Assert-Desktop
    Assert-Original
    Assert-File "$desktop\modules.json" $sharedModules
    Invoke-Fixture 'remove-shared-client' -Uninstall
    Assert-Original
    Write-Host 'PASS original first, differing versions, independent upgrades and uninstall'
    Reset-Case

    Invoke-Fixture 'desktop-first'
    Assert-Desktop -Platform
    Assert-Image $desktopImage
    $modules = '{"modules":["xiaomi","quickshare"]}'
    [IO.File]::WriteAllText("$desktop\modules.json", $modules)
    Set-Original '3.6.8'
    [IO.File]::WriteAllText("$desktop\ordinary.txt", 'older client file')
    Invoke-Fixture 'desktop-after-takeover'
    Assert-Original
    Assert-Desktop -Platform
    Assert-File "$desktop\modules.json" $modules
    Invoke-Fixture 'remove-after-takeover' -Uninstall
    Assert-Original
    Write-Host 'PASS desktop first, original takes over service, desktop update and uninstall'
    Reset-Case

    Set-Original '3.6.8'
    Remove-Item -LiteralPath $service -Recurse
    [IO.File]::WriteAllText("$original\lan-share-only", 'original')
    Invoke-Fixture 'original-no-service'
    Assert-Desktop
    Assert-Absent $service
    Assert-File "$desktop\lan-share-only"
    if ('localsend' -notin (Get-Content "$desktop\modules.json" -Raw | ConvertFrom-Json).modules) { throw 'Missing LAN defaults' }
    Invoke-Fixture 'remove-desktop-lan' -Uninstall
    Assert-File "$original\lan-share-only" 'original'
    Assert-Absent $service
    Write-Host 'PASS original in LAN mode remains untouched'
    Reset-Case

    Invoke-Fixture 'desktop-alone'
    Assert-Desktop -Platform
    Assert-Image $desktopImage
    Invoke-Fixture 'remove-sole-client' -Uninstall
    Assert-Absent $registration
    Assert-Absent $service
    Write-Host 'PASS standalone desktop uninstalls its own simulated service'
} finally {
    if ($mockCreated -and (Test-Path -LiteralPath $mock)) { Remove-Item -LiteralPath $mock -Recurse -Force }
    if ($stageCreated -and (Test-Path -LiteralPath $stage)) { Remove-Item -LiteralPath $stage -Recurse -Force }
    if (Test-Path -LiteralPath $sandbox) { Remove-Item -LiteralPath $sandbox -Recurse -Force }
}
