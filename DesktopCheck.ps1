#requires -Version 7.2
# Run with pwsh ./DesktopCheck.ps1 after Prepare.py Test. Only the isolated
# fixture and its matching uninstaller run. All mock payloads are inert.
[CmdletBinding()]
param([switch]$CompileOnly)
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
& powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$PSScriptRoot\RepairService.ps1" -SelfTest
if ($LASTEXITCODE) { throw 'RepairService self-test failed' }
$scriptText = [IO.File]::ReadAllText($source)
$live = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'U\rust\crates\nekodrop-gpui\src\live.rs'))
$restart = [regex]::Match($live, '(?s)const INSTALL: &str = r#"(.*?)"#;').Groups[1].Value
if (!$restart.Contains("'/QDRELAUNCHBYCLIENT'") -or $restart -match '(?i)-Verb\s+RunAs|\s-Wait\b' -or
    !$restart.Contains('$setup.WaitForExit()') -or !$restart.Contains('IsInRole(') -or
    !$restart.Contains('Get-FileHash -InputStream') -or !$restart.Contains('SHA-256 mismatch') -or
    !$scriptText.Contains('PrivilegesRequired=admin') -or !$scriptText.Contains('skipifsilent runasoriginaluser')) {
    throw 'Update must verify the installer, elevate only the Inno install phase and restart once as the desktop user'
}
[void][scriptblock]::Create($restart)
& powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$PSScriptRoot\CloseClient.ps1" -Mode SelfTest
if ($LASTEXITCODE) { throw 'CloseClient identity test failed' }
if ($scriptText -match '(?im)^AppMutex=' -or !$scriptText.Contains('Result := RequestClientExit;') -or
    !$scriptText.Contains('if TransferClientPresent then begin')) { throw 'Missing cooperative setup or uninstall guard' }
$stage = Join-Path $PSScriptRoot 'U\build\stage'
$id = [guid]::NewGuid().ToString('N')
$sandbox = Join-Path ([IO.Path]::GetTempPath()) "QingDropTest-$id"
if ($sandbox -match "['{};\[\]]") { throw 'Use a simple local TEMP directory for the Inno fixture.' }
$mock = "HKCU:\Software\QingDropTest-$id"
$registration = "$mock\Host"
$service = "$mock\Service"
$owner = "$mock\Owner"
$original = Join-Path $sandbox 'nekodrop'
$defaultDesktop = Join-Path $sandbox 'QingDrop'
$fixture = Join-Path $sandbox 'fixture.exe'
$originalImage = '"{0}\nekodrop-engine.exe" service' -f $original
foreach ($path in $mock,$sandbox,$stage) {
    if (Test-Path -LiteralPath $path) { throw "Expected an unused test path: $path" }
}
foreach ($dir in "$PSScriptRoot\U","$PSScriptRoot\U\build") {
    if ((Test-Path -LiteralPath $dir) -and ((Get-Item -LiteralPath $dir -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Unexpected build path: $dir"
    }
}

function Set-DesktopFixture([string]$Directory) {
    $script:desktop = $Directory
    $script:uninstaller = Join-Path $Directory 'unins000.exe'
    $script:desktopImage = '"{0}\nekodrop-engine.exe" service' -f $Directory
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
function Invoke-Fixture([string]$Case, [switch]$Uninstall, [string]$Directory, [switch]$Reject,
                        [ValidateSet('manual','client','legacy','elevated','show')][string]$Launch = 'manual') {
    $program = if ($Uninstall) { $uninstaller } else { $fixture }
    Assert-File $program
    $arguments = @('/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART','/SP-',('/LOG="{0}\{1}.log"' -f $sandbox,$Case))
    if (!$Uninstall) {
        if ($Launch -ne 'manual') { $arguments[0] = '/SILENT' }
        switch ($Launch) {
            'client'   { $arguments += '/QDRELAUNCHBYCLIENT' }
            'elevated' { $arguments += '/TESTELEVATED','/SHOWAPP' }
            'show'     { $arguments += '/SHOWAPP' }
        }
        $arguments += '/TASKS=mcp'
        if ($Directory) { $arguments += ('/DIR="{0}"' -f $Directory) }
    }
    $result = Start-Process -FilePath $program -ArgumentList $arguments -PassThru -Wait
    # Only a refusal at PrepareToInstall counts as a rejected destination.
    $expected = if ($Reject) { 7 } else { 0 }
    if ($result.ExitCode -ne $expected) {
        Get-Content "$sandbox\$Case.log" -Tail 20 -ErrorAction SilentlyContinue
        throw "$Case returned $($result.ExitCode), expected $expected"
    }
    if (!$Uninstall -and !$Reject) {
        $action = if ($Launch -in 'manual','show') { 'silent launch' } else { 'no silent launch' }
        if (![IO.File]::ReadAllText("$sandbox\$Case.log").Contains("QingDrop fixture: $action")) {
            throw "Unexpected $Launch launch decision in $Case"
        }
    }
    if ($Uninstall) {
        foreach ($item in $owner,$uninstaller,"$desktop\nekodrop-gpui.exe","$desktop\qingdrop-engine.exe","$desktop\ordinary.txt","$desktop\RepairService.ps1","$desktop\repair\install.ps1") {
            Assert-Absent $item
        }
    }
}
function Invoke-WizardFixture {
    # Let the fixture operate the visible wizard, without /TASKS or silent mode.
    Assert-File $fixture
    $log = Join-Path $sandbox 'wizard.log'
    $arguments = @('/QINGTEST=yes','/LANG=zh','/SP-','/NORESTART',('/LOG="{0}"' -f $log))
    $process = Start-Process -FilePath $fixture -ArgumentList $arguments -PassThru
    try {
        if (!$process.WaitForExit(90000)) {
            # Inno's loader starts a child process for the wizard.
            $process.Kill($true)
            [void]$process.WaitForExit(10000)
            throw 'Fixture wizard did not finish within 90 seconds'
        }
        if ($process.ExitCode -ne 0) { throw "Fixture wizard returned $($process.ExitCode)" }
        Assert-File $log
        if ($env:GITHUB_ACTIONS -eq 'true' -and $env:RUNNER_TEMP) {
            foreach ($view in 'folder','tasks','ready','finished') {
                $snap = Join-Path $sandbox "wizard-$view.bmp"
                if (Test-Path -LiteralPath $snap -PathType Leaf) {
                    Copy-Item -LiteralPath $snap -Destination "$env:RUNNER_TEMP/wizard-$view.bmp" -Force
                }
            }
        }
        $text = [IO.File]::ReadAllText($log)
        foreach ($line in ($text -split "`n")) {
            if ($line -match 'QingDrop heading|QingDrop font|QingDrop setup progress') { Write-Host $line }
        }
        foreach ($marker in 'QingDrop directory page OK','QingDrop setup progress checks OK','QingDrop native tasks OK','QingDrop native finish OK') {
            if (!$text.Contains($marker)) { throw "Missing wizard check: $marker" }
        }
    } catch {
        Get-Content -LiteralPath $log -Tail 30 -ErrorAction SilentlyContinue
        throw
    } finally {
        $process.Dispose()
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
    # A co-installed copy must still be able to recover after the original is removed.
    Assert-File "$desktop\RepairService.ps1"
    Assert-File "$desktop\repair\install.ps1" "throw 'Mock payload must not run'"
    Assert-File "$desktop\uninstall.ps1" "throw 'Mock payload must not run'"
    foreach ($file in 'tap-windows.exe','driver\test.txt','shell\test.txt') {
        Assert-File "$desktop\repair\$file" "fixture $file"
    }
    foreach ($file in 'nekodrop-engine.exe','driver\test.txt','radio\test.txt','radio\firmware\iwlwifi-so-a0-gf-a0-68.ucode','awdl\test.txt') {
        Assert-File "$desktop\$file" "fixture $file"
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
        'shell\test.txt','driver\test.txt','radio\test.txt','radio\firmware\iwlwifi-so-a0-gf-a0-68.ucode','awdl\test.txt','tap-windows.exe','setup-tap.ps1',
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

    if ([Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        $probe = Join-Path $sandbox '安全目录 QingDrop'
        & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$PSScriptRoot\SecureDir.ps1" -Probe -Target $probe
        if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $probe -PathType Container)) { throw 'ACL probe failed' }
        Write-Host 'PASS custom installation directory ACL'
    }

    # Compile the shipping branch for syntax and source coverage only.
    & $compiler /Q "/O$sandbox" /Fcompile-only $source
    if ($LASTEXITCODE -ne 0) { throw 'Production branch failed to compile with mock files' }
    Assert-File "$sandbox\compile-only.exe"
    Remove-Item -LiteralPath "$sandbox\compile-only.exe"
    foreach ($required in '#ifdef Fixture','AppId=QingDropTest-{#Fixture}','PrivilegesRequired=lowest',
             'CreateUninstallRegKey=no','FixtureRoot + "\QingDrop"','Hive = HKCU64;') {
        if (!$scriptText.Contains($required)) { throw "Missing installer isolation marker: $required" }
    }
    Assert-Absent $fixture
    & $compiler /Q "/DFixture=$id" "/DFixtureRoot=$sandbox" "/O$sandbox" /Ffixture $source
    if ($LASTEXITCODE -ne 0) { throw 'Fixture failed to compile' }
    Assert-File $fixture
    if ($CompileOnly) { Write-Host "PASS early production and fixture Inno compilation"; return }
    New-Item -Path $mock | Out-Null
    $mockCreated = $true

    Set-DesktopFixture $defaultDesktop
    Set-Original '3.6.8'
    Invoke-Fixture 'original-first' -Launch show
    Assert-Desktop
    Assert-Original
    $sharedModules = '{"modules":["localsend","mta"]}'
    [IO.File]::WriteAllText("$desktop\modules.json", $sharedModules)
    Set-Original '9.1.2'
    [IO.File]::WriteAllText("$desktop\ordinary.txt", 'older client file')
    Invoke-Fixture 'original-updated' -Launch legacy
    Assert-Desktop
    Assert-Original
    Assert-File "$desktop\modules.json" $sharedModules
    Invoke-Fixture 'remove-shared-client' -Uninstall
    Assert-Original
    Write-Host 'PASS original first, differing versions, independent upgrades and uninstall'
    Reset-Case

    Invoke-Fixture 'desktop-first' -Launch elevated
    Assert-Desktop -Platform
    Assert-Image $desktopImage
    $modules = '{"modules":["xiaomi","quickshare"]}'
    [IO.File]::WriteAllText("$desktop\modules.json", $modules)
    Set-Original '3.6.8'
    [IO.File]::WriteAllText("$desktop\ordinary.txt", 'older client file')
    Invoke-Fixture 'desktop-after-takeover' -Launch client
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
    if ('dragfloat' -notin (Get-Content "$desktop\modules.json" -Raw | ConvertFrom-Json).modules) { throw 'Missing drop window default' }
    if ('localsend' -notin (Get-Content "$desktop\modules.json" -Raw | ConvertFrom-Json).modules) { throw 'Missing LAN defaults' }
    Invoke-Fixture 'remove-desktop-lan' -Uninstall
    Assert-File "$original\lan-share-only" 'original'
    Assert-Absent $service
    Write-Host 'PASS original in LAN mode remains untouched'
    Reset-Case

    Set-Original '3.6.8'
    Invoke-Fixture 'paired-before-removal'
    Assert-Original
    foreach ($item in $registration,$service,$original) { Remove-Item -LiteralPath $item -Recurse -Force }
    Assert-Desktop
    Assert-Absent $service
    Invoke-Fixture 'recover-after-original-removed'
    Assert-Desktop -Platform
    Assert-Image $desktopImage
    Invoke-Fixture 'remove-recovered' -Uninstall
    Assert-Absent $service
    Write-Host 'PASS protected repair payload survives removal of original, own installation reclaims service'
    Reset-Case

    # Simulate the registration surviving a failed old uninstall. Do not
    # redirect an unverified service from the fixture; only check routing.
    Set-Original '3.6.8'
    foreach ($item in $registration,$original) { Remove-Item -LiteralPath $item -Recurse -Force }
    Invoke-Fixture 'retired-original'
    Assert-Desktop
    Assert-Image $originalImage
    if (!(Get-Content "$sandbox\retired-original.log" -Raw).Contains('QingDrop inspect remaining registration')) {
        throw 'Did not detect orphaned service registration'
    }
    Invoke-Fixture 'remove-orphan-client' -Uninstall
    Assert-Image $originalImage
    Write-Host 'PASS orphaned service routed to recovery without overwriting a foreign image'
    Reset-Case

    Invoke-Fixture 'desktop-alone'
    Assert-Desktop -Platform
    Assert-Image $desktopImage
    # Simulate failed download after binding has changed (Trial 7).
    New-ItemProperty -LiteralPath $owner -Name RecoveryPending -Value $desktop -PropertyType String -Force | Out-Null
    [IO.File]::WriteAllText("$desktop\radio\firmware\iwlwifi-so-a0-gf-a0-68.ucode",'truncated')
    Invoke-Fixture 'retry-after-firmware-failure'
    Assert-Desktop -Platform
    Assert-Image $desktopImage
    if ((Get-Item -LiteralPath $owner).GetValue('RecoveryPending')) { throw 'Remaining repair marker after successful upgrade' }
    Write-Host 'PASS upgrade replaces incomplete firmware and clears completed repair'
    Invoke-Fixture 'remove-sole-client' -Uninstall
    Assert-Absent $registration
    Assert-Absent $service
    Write-Host 'PASS standalone desktop uninstalls its own simulated service'
    Reset-Case

    Invoke-WizardFixture
    Assert-Desktop -Platform
    Assert-Image $desktopImage
    Invoke-Fixture 'remove-wizard' -Uninstall
    Assert-Absent $service
    Write-Host 'PASS interactive directory, tasks and finish pages, installation and uninstall'
    Reset-Case

    Set-DesktopFixture (Join-Path $sandbox '轻传 测试\自定义目录')
    Invoke-Fixture 'custom-first' -Directory $desktop
    Assert-Desktop -Platform
    Assert-Image $desktopImage
    Assert-Absent $defaultDesktop
    [IO.File]::WriteAllText("$desktop\modules.json", $modules)
    [IO.File]::WriteAllText("$desktop\ordinary.txt", 'older client file')
    # No /DIR on update. The fixture has no Inno uninstall registry entry.
    Invoke-Fixture 'custom-upgrade'
    Assert-Desktop -Platform
    Assert-Image $desktopImage
    Assert-File "$desktop\modules.json" $modules
    Assert-Absent $defaultDesktop
    Invoke-Fixture 'reject-moved-upgrade' -Directory $defaultDesktop -Reject
    Assert-Desktop -Platform
    Assert-Image $desktopImage
    Assert-File "$desktop\modules.json" $modules
    Assert-Absent $defaultDesktop
    Invoke-Fixture 'remove-custom' -Uninstall
    Assert-Absent "$desktop\nekodrop-engine.exe"
    Assert-Absent $service
    Assert-Absent $registration
    Write-Host 'PASS Chinese path with spaces, upgrade without /DIR, relocation refused, service ownership and uninstall'
    Reset-Case

    Set-Original '3.6.8'
    Invoke-Fixture 'reject-original' -Directory $original -Reject
    Assert-Original
    Assert-Absent $owner
    Invoke-Fixture 'reject-original-child' -Directory "$original\QingDrop" -Reject
    Assert-Original
    Assert-Absent $owner
    $occupied = Join-Path $sandbox '其他 应用'
    [IO.Directory]::CreateDirectory($occupied) | Out-Null
    [IO.File]::WriteAllText("$occupied\ordinary.txt", 'unrelated file')
    Invoke-Fixture 'reject-occupied' -Directory $occupied -Reject
    Assert-File "$occupied\ordinary.txt" 'unrelated file'
    if (@(Get-ChildItem -LiteralPath $occupied -Force).Count -ne 1) { throw 'Wrote into an unrelated directory' }
    Assert-Original
    Assert-Absent $owner
    Assert-Absent $defaultDesktop
    Write-Host 'PASS conflicting destinations rejected without changing the original or unrelated files'

    Invoke-Fixture 'custom-with-original' -Directory $desktop
    Assert-Desktop
    Assert-Original
    [IO.File]::WriteAllText("$desktop\ordinary.txt", 'older client file')
    Invoke-Fixture 'custom-shared-upgrade'
    Assert-Desktop
    Assert-Original
    Assert-Absent $defaultDesktop
    Invoke-Fixture 'remove-custom-shared' -Uninstall
    Assert-Original
    Write-Host 'PASS custom path with original installed, update and uninstall preserve original service and files'
} finally {
    if ($mockCreated -and (Test-Path -LiteralPath $mock)) { Remove-Item -LiteralPath $mock -Recurse -Force }
    if ($stageCreated -and (Test-Path -LiteralPath $stage)) { Remove-Item -LiteralPath $stage -Recurse -Force }
    if (Test-Path -LiteralPath $sandbox) { Remove-Item -LiteralPath $sandbox -Recurse -Force }
}
