#requires -Version 5.1
# SPDX-License-Identifier: GPL-2.0-only
# QingDrop 2026-12-28. Explicit GPUI recovery action, never run on app startup.
[CmdletBinding()]
param([switch]$SelfTest)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Test-LocalDirectory([string]$Path) {
    if ($Path -notmatch '^[a-zA-Z]:\\[^\\]' -or $Path.Substring(3) -match '[/:*?"<>|%\[\]\x00-\x1f]|[ .](\\|$)|\\\\|\\$') {
        return $false
    }
    try { return ([IO.Path]::GetFullPath($Path) -ieq $Path) } catch { return $false }
}

# Changes to an existing service are restricted to Start-Service, and only
# when the service manager and the registry agree on the registered image.
function Get-Action([bool]$Official, [string]$Origin, [string]$Target,
                    [bool]$Reg, [string]$Image, [bool]$Scm, [string]$Command,
                    [string]$State, [string]$Mode) {
    if (!(Test-LocalDirectory $Target)) { return 'Block' }
    if (!$Reg -and !$Scm) {
        if ($Official) { return 'OriginalMissing' }
        return 'Install'
    }
    if ($Reg -ne $Scm) { return 'Removing' }
    if ($Command -ine $Image) { return 'Block' }
    if ($Official) {
        $Origin = $Origin.TrimEnd('\')
        if (!(Test-LocalDirectory $Origin) -or $Origin -ieq $Target) { return 'Block' }
        $Expected = '"{0}\nekodrop-engine.exe" service' -f $Origin
    } else {
        $Expected = '"{0}\nekodrop-engine.exe" service' -f $Target
    }
    if ($Image -ine $Expected) { return 'Block' }
    if ($Mode -eq 'Disabled') { return 'Disabled' }
    if ($State -eq 'Running') { return 'Running' }
    if ($State -eq 'Stopped') { return 'Start' }
    return 'Pending'
}

if ($SelfTest) {
    $here = 'D:\Other Folder\QingDrop'
    $there = 'C:\Program Files\NekoDrop'
    $ours = '"{0}\nekodrop-engine.exe" service' -f $here
    $other = '"{0}\nekodrop-engine.exe" service' -f $there
    if ((Get-Action $false '' $here $false '' $false '' '' '') -ne 'Install' -or
        (Get-Action $true $there $here $false '' $false '' '' '') -ne 'OriginalMissing' -or
        (Get-Action $true $there $here $true $other $true $other 'Stopped' 'Auto') -ne 'Start' -or
        (Get-Action $true $there $here $true $ours $true $ours 'Stopped' 'Auto') -ne 'Block' -or
        (Get-Action $false '' $here $true $other $true $other 'Stopped' 'Auto') -ne 'Block' -or
        (Get-Action $false '' $here $true $ours $true $other 'Stopped' 'Auto') -ne 'Block' -or
        (Get-Action $false '' $here $true $ours $false '' '' '') -ne 'Removing' -or
        (Get-Action $false '' $here $false '' $true $ours 'Stopped' 'Auto') -ne 'Removing' -or
        (Get-Action $false '' $here $true $ours $true $ours 'Stopped' 'Disabled') -ne 'Disabled' -or
        (Get-Action $false '' $here $true $ours $true $ours 'Stopped' 'Manual') -ne 'Start' -or
        (Get-Action $false '' $here $true $ours $true $ours 'Running' 'Auto') -ne 'Running' -or
        (Get-Action $false '' $here $true $ours $true $ours 'Start Pending' 'Auto') -ne 'Pending' -or
        (Get-Action $false '' 'D:\x\..\app' $false '' $false '' '' '') -ne 'Block') {
        throw 'QingDrop recovery ownership test failed.'
    }
    Write-Host 'QingDrop service recovery ownership checks passed.'
    exit 0
}

# Never use a user-provided path or user module directory in this helper.
if (![Environment]::Is64BitProcess -or $PSVersionTable.PSEdition -ne 'Desktop') { exit 1 }
$principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
if (!$principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { exit 1 }
$system = [Environment]::SystemDirectory
$env:PSModulePath = "$PSHOME\Modules"
$env:Path = "$system;$PSHOME;$system\wbem"
$machine = [Microsoft.Win32.Registry]::LocalMachine
$target = $PSScriptRoot
$hostKey = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{6C1F2E7A-4B8E-4E57-9C61-5E2B1D0A9F31}_is1'
$serviceKey = 'SYSTEM\CurrentControlSet\Services\NekoDropService'
$raw = [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames

function Get-CurrentAction {
    $officialKey = $service = $null
    try {
        $officialKey = $machine.OpenSubKey($hostKey)
        $service = $machine.OpenSubKey($serviceKey)
        $origin = if ($officialKey) { $officialKey.GetValue('InstallLocation', '', $raw) } else { '' }
        $image = if ($service) { $service.GetValue('ImagePath', '', $raw) } else { '' }
        if ($service -and $service.GetValue('DeleteFlag', 0) -eq 1) { return 'Removing' }
        $scm = Get-CimInstance -ClassName Win32_Service -Filter "Name='NekoDropService'" -ErrorAction Stop
        if (!$scm) {
            return Get-Action ($null -ne $officialKey) $origin $target ($null -ne $service) $image $false '' '' ''
        }
        return Get-Action ($null -ne $officialKey) $origin $target ($null -ne $service) $image $true $scm.PathName $scm.State $scm.StartMode
    } finally {
        if ($officialKey) { $officialKey.Dispose() }
        if ($service) { $service.Dispose() }
    }
}

function Assert-Private([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked repair component.' }
    $acl = Get-Acl -LiteralPath $Path
    if ($Path -ieq $target -and (!$acl.AreAccessRulesProtected -or
        $acl.GetOwner([Security.Principal.SecurityIdentifier]).Value -notin 'S-1-5-32-544','S-1-5-18')) {
        throw 'Installation folder is not protected.'
    }
    foreach ($rule in $acl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier])) {
        if ($rule.AccessControlType -eq 'Allow' -and $rule.IdentityReference.Value -notin 'S-1-5-32-544','S-1-5-18' -and
            ([int64]$rule.FileSystemRights -band 0x500D0156)) { throw 'Repair component is writable.' }
    }
}
function Assert-Tree([string]$Path) {
    Assert-Private $Path
    foreach ($entry in [IO.Directory]::EnumerateFileSystemEntries($Path)) {
        if ([IO.Directory]::Exists($entry)) { Assert-Tree $entry } else { Assert-Private $entry }
    }
}

function Invoke-Repair {
    $owner = $machine.OpenSubKey('SOFTWARE\QingDropDesktop')
    if (!$owner) { return 19 }
    try {
        if ('Path' -notin $owner.GetValueNames() -or $owner.GetValueKind('Path') -ne [Microsoft.Win32.RegistryValueKind]::String -or
            $owner.GetValue('Path', '', $raw) -ine $target -or !(Test-LocalDirectory $target)) { return 19 }
    } finally { $owner.Dispose() }
    if ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($target)).DriveType -ne 'Fixed') { return 19 }
    for ($p = [IO.DirectoryInfo]::new($target); $null -ne $p; $p = $p.Parent) {
        if ($p.Attributes -band [IO.FileAttributes]::ReparsePoint) { return 19 }
    }
    Assert-Private $target
    Assert-Private "$target\RepairService.ps1"
    $action = Get-CurrentAction
    # Windows can retain the service key while an uninstaller or the Services
    # console holds an open handle. Never remove this key or rewrite ImagePath.
    for ($n = 0; $n -lt 5 -and $action -in 'Removing','OriginalMissing'; $n++) {
        Start-Sleep -Milliseconds 400
        $action = Get-CurrentAction
    }
    switch ($action) {
        'OriginalMissing' { return 17 }
        'Removing' { return 18 }
        'Disabled' { return 13 }
        'Running' { return 16 }
        'Pending' { return 15 }
        'Start' {
            if ((Get-CurrentAction) -ne 'Start') { return 10 }
            Start-Service -Name NekoDropService -ErrorAction Stop
        }
        'Install' {
            foreach ($dir in 'repair','driver','radio','awdl') {
                if (![IO.Directory]::Exists("$target\$dir")) { return 20 }
                Assert-Tree "$target\$dir"
            }
            foreach ($file in 'nekodrop-gpui.exe','nekodrop-engine.exe','qingdrop-engine.exe','setup-tap.ps1',
                               'nekodrop-plugin-host.exe','nekodrop-huaweishare.exe','nekodrop-flclash-link.exe',
                               'repair\install.ps1','repair\tap-windows.exe','repair\shell\signtool.exe') {
                if (![IO.File]::Exists("$target\$file")) { return 20 }
                Assert-Private "$target\$file"
            }
            if ((Get-CurrentAction) -ne 'Install') { return 10 }
            # The upstream installer repeats its own platform check before each
            # operation. Run it in a separate process to isolate trap/exit.
            & "$PSHOME\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$target\repair\install.ps1" -Target $target -Modules auto -RepairService | Out-Host
            if ($LASTEXITCODE -ne 0) { return $LASTEXITCODE }
        }
        default { return 10 }
    }
    $service = Get-Service -Name NekoDropService -ErrorAction Stop
    try { $service.WaitForStatus('Running', [TimeSpan]::FromSeconds(25)) }
    finally { $service.Dispose() }
    if ((Get-CurrentAction) -ne 'Running') { return 1 }
    return 0
}

$created = $false
$guard = [Threading.Mutex]::new($true, 'Global\QingDropDesktopInstaller', [ref]$created)
try {
    if (!$created) { exit 15 }
    exit (Invoke-Repair)
} catch {
    Write-Host $_.Exception.Message
    exit 1
} finally {
    if ($created) { $guard.ReleaseMutex() }
    $guard.Dispose()
}
