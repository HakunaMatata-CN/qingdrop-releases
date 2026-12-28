#requires -Version 5.1
# SPDX-License-Identifier: GPL-2.0-only
# QingDrop 2026-12-28. Invoked by the installer or a user-requested repair only.
[CmdletBinding()]
param([switch]$SelfTest, [switch]$AfterSetup)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Test-LocalDirectory([string]$Path) {
    if ($Path -notmatch '^[a-zA-Z]:\\[^\\]' -or $Path.Substring(3) -match '[/:*?"<>|%\[\]\x00-\x1f]|[ .](\\|$)|\\\\|\\$') {
        return $false
    }
    try { return ([IO.Path]::GetFullPath($Path) -ieq $Path) } catch { return $false }
}

# Ownership is checked before an action. A different path requires separate
# proof that the former installation no longer exists before any change.
function Get-Action([bool]$Official, [string]$Origin, [string]$Target,
                    [bool]$Reg, [string]$Image, [bool]$Scm, [string]$Command,
                    [string]$State, [string]$Mode) {
    if (!(Test-LocalDirectory $Target)) { return 'Block' }
    if (!$Reg -and !$Scm) {
        if ($Official) { return 'OriginalMissing' }
        return 'Install'
    }
    if ($Reg -ne $Scm) { return 'Removing' }
    if ($Command -ine $Image) { return 'Mismatch' }
    if ($Official) {
        $Origin = $Origin.TrimEnd('\')
        if (!(Test-LocalDirectory $Origin) -or $Origin -ieq $Target) { return 'Block' }
        $Expected = '"{0}\nekodrop-engine.exe" service' -f $Origin
    } else {
        $Expected = '"{0}\nekodrop-engine.exe" service' -f $Target
    }
    if ($Image -ine $Expected) {
        if ($Official) { return 'Block' }
        return 'Inspect'
    }
    if ($Mode -eq 'Disabled') { return 'Disabled' }
    if ($State -eq 'Running') { return 'Running' }
    if ($State -eq 'Stopped') { return 'Start' }
    return 'Pending'
}

# Old uninstalls can leave a STOPPED registration, for example when
# returning the adapter failed. Do not run or remove anything from its path.
function Find-RetiredImage([string]$Image, [string]$Here) {
    if ($Image -notmatch '\A"(?<folder>[A-Za-z]:\\[^"]+)\\(?:nekodrop-engine\.exe" service|nekodrop-service-rs\.exe")\z') {
        return $null
    }
    $old = $Matches['folder']
    if (!(Test-LocalDirectory $old) -or $old -ieq $Here -or
        $old.StartsWith($Here+'\',[StringComparison]::OrdinalIgnoreCase) -or
        $Here.StartsWith($old+'\',[StringComparison]::OrdinalIgnoreCase)) { return $null }
    return $old
}
function Test-Leftover([string]$Folder, [string]$Display, [string]$Account, [int]$Kind,
                       [string]$Description, [string]$State, [int]$ServicePid, [string]$Mode) {
    return ($Folder -and $Display -ieq 'nekodrop AirDrop' -and $Account -ieq 'LocalSystem' -and
        $Kind -eq 16 -and $Description -eq 'AirDrop on the built-in Wi-Fi card: owns the card while AirDrop is on.' -and
        $State -eq 'Stopped' -and $ServicePid -eq 0 -and $Mode -in 'Auto','Manual')
}
function Test-Removed([string]$Folder) {
    # Demand a mounted fixed drive and positively check for an absent
    # folder or absent binaries. Access denied or a link is not absence.
    try {
        if (!(Test-LocalDirectory $Folder)) { return $false }
        $root = [IO.Path]::GetPathRoot($Folder)
        $drive = [IO.DriveInfo]::new($root)
        if (!$drive.IsReady -or $drive.DriveType -ne 'Fixed') { return $false }
        $dir = $root
        foreach ($part in $Folder.Substring(3).Split('\')) {
            $dir = [IO.Path]::Combine($dir,$part)
            try { $attrs=[IO.File]::GetAttributes($dir) }
            catch [IO.FileNotFoundException] { return $true }
            catch [IO.DirectoryNotFoundException] { return $true }
            if (($attrs -band [IO.FileAttributes]::ReparsePoint) -or !($attrs -band [IO.FileAttributes]::Directory)) { return $false }
        }
        foreach ($entry in [IO.Directory]::EnumerateFileSystemEntries($dir)) {
            if ([IO.Path]::GetFileName($entry) -match '^(?:nekodrop(?:-engine|-service-rs|-gpui)?|NekoDropService|qingdrop-engine|unins\d+)\.exe$') { return $false }
        }
        return $true
    } catch { return $false }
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
        (Get-Action $false '' $here $true $other $true $other 'Stopped' 'Auto') -ne 'Inspect' -or
        (Get-Action $false '' $here $true $ours $true $other 'Stopped' 'Auto') -ne 'Mismatch' -or
        (Get-Action $false '' $here $true $ours $false '' '' '') -ne 'Removing' -or
        (Get-Action $false '' $here $false '' $true $ours 'Stopped' 'Auto') -ne 'Removing' -or
        (Get-Action $false '' $here $true $ours $true $ours 'Stopped' 'Disabled') -ne 'Disabled' -or
        (Get-Action $false '' $here $true $ours $true $ours 'Stopped' 'Manual') -ne 'Start' -or
        (Get-Action $false '' $here $true $ours $true $ours 'Running' 'Auto') -ne 'Running' -or
        (Get-Action $false '' $here $true $ours $true $ours 'Start Pending' 'Auto') -ne 'Pending' -or
        (Get-Action $false '' 'D:\x\..\app' $false '' $false '' '' '') -ne 'Block') {
        throw 'QingDrop recovery ownership test failed.'
    }
    $desc = 'AirDrop on the built-in Wi-Fi card: owns the card while AirDrop is on.'
    if ((Find-RetiredImage $other $here) -ine $there -or
        (Find-RetiredImage $ours $here) -or (Find-RetiredImage ($other + ' extra') $here) -or
        (Find-RetiredImage '"C:\NekoDrop\other.exe" service' $here) -or
        (Find-RetiredImage '"C:\NekoDrop\..\nekodrop-engine.exe" service' $here) -or
        !(Test-Leftover $there 'nekodrop AirDrop' 'LocalSystem' 16 $desc 'Stopped' 0 'Auto') -or
        (Test-Leftover $there 'nekodrop AirDrop' 'LocalSystem' 16 $desc 'Running' 123 'Auto') -or
        (Test-Leftover $there 'nekodrop AirDrop' 'LocalSystem' 16 $desc 'Stopped' 0 'Disabled') -or
        (Test-Leftover $there 'nekodrop AirDrop' 'LocalSystem' 16 $desc 'Stopped' 1 'Auto') -or
        (Test-Leftover $there 'other' 'LocalSystem' 16 $desc 'Stopped' 0 'Auto') -or
        (Test-Leftover $there 'nekodrop AirDrop' 'LocalService' 16 $desc 'Stopped' 0 'Auto')) {
        throw 'Orphan service checks failed.'
    }
    $probe = [IO.Path]::Combine([IO.Path]::GetTempPath(), 'QingDrop-Old-' + [guid]::NewGuid().ToString('N'))
    if (!(Test-Removed $probe)) { throw 'Missing previous installation not recognized' }
    [void][IO.Directory]::CreateDirectory($probe)
    try {
        [IO.File]::WriteAllText("$probe\nekodrop-engine.exe",'stub')
        if (Test-Removed $probe) { throw 'Existing engine wrongly recognized as removed' }
        [IO.File]::Delete("$probe\nekodrop-engine.exe")
        [IO.File]::WriteAllText("$probe\unins000.exe",'stub')
        if (Test-Removed $probe) { throw 'Existing uninstaller wrongly recognized as removed' }
    } finally { [IO.Directory]::Delete($probe,$true) }
    Write-Host 'QingDrop recovery checks passed: ownership, stale image, removed folder and retained files.'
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
        $next = Get-Action ($null -ne $officialKey) $origin $target ($null -ne $service) $image $true $scm.PathName $scm.State $scm.StartMode
        if ($next -ne 'Inspect') { return $next }
        $old = Find-RetiredImage $image $target
        if (!$old) { return 'Block' }
        if ($scm.StartMode -eq 'Disabled') { return 'Disabled' }
        if ($scm.State -ne 'Stopped' -or $scm.ProcessId -ne 0) { return 'ForeignActive' }
        if (!(Test-Leftover $old $scm.DisplayName $scm.StartName $service.GetValue('Type',0) $scm.Description $scm.State $scm.ProcessId $scm.StartMode)) {
            return 'Block'
        }
        if (!(Test-Removed $old)) { return 'FilesRemain' }
        $tasks = @(Get-ScheduledTask -ErrorAction Stop | Where-Object { $_.TaskPath -eq '\' -and $_.TaskName -eq 'NekoDrop-WiFi-Recovery' })
        if (@($tasks | Where-Object { $_.State -in 'Running','Queued' }).Count) { return 'Pending' }
        $script:retired = $scm
        return 'Recover'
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

function Test-OwnBinding {
    $originKey = $machine.OpenSubKey($hostKey)
    if ($originKey) { $originKey.Dispose(); return $false }
    $ownImage = '"{0}\nekodrop-engine.exe" service' -f $target
    return ([Microsoft.Win32.Registry]::GetValue("HKEY_LOCAL_MACHINE\$serviceKey",'ImagePath','') -ieq $ownImage)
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
    $pendingKey = 'SOFTWARE\QingDropDesktop'
    $pending = [Microsoft.Win32.Registry]::GetValue("HKEY_LOCAL_MACHINE\$pendingKey",'RecoveryPending','')
    $action = Get-CurrentAction
    if ($action -eq 'Start' -and $pending -ieq $target -and !$AfterSetup -and (Test-OwnBinding)) {
        $action = 'Resume'
    }
    # Windows can retain the service key while an uninstaller or the Services
    # console holds an open handle. Never remove this key or rewrite ImagePath.
    for ($n = 0; $n -lt 5 -and $action -in 'Removing','OriginalMissing'; $n++) {
        Start-Sleep -Milliseconds 400
        $action = Get-CurrentAction
    }
    if ($AfterSetup -and $action -notin 'Recover','Install') {
        # This route runs only if an unregistered foreign path was seen at
        # setup time. An owner that appeared since then may be a concurrent
        # installation. Never start it via this path.
        if ($action -eq 'Removing') { return 18 }
        if ($action -eq 'FilesRemain') { return 22 }
        if ($action -eq 'ForeignActive') { return 23 }
        if ($action -eq 'Disabled') { return 13 }
        return 10
    }
    switch ($action) {
        'OriginalMissing' { return 17 }
        'Mismatch' { return 21 }
        'FilesRemain' { return 22 }
        'ForeignActive' { return 23 }
        'Removing' { return 18 }
        'Disabled' { return 13 }
        'Running' { return 16 }
        'Pending' { return 15 }
        'Start' {
            if ((Get-CurrentAction) -ne 'Start') { return 15 }
            Start-Service -Name NekoDropService -ErrorAction Stop
        }
        { $_ -in 'Install','Recover','Resume' } {
            foreach ($dir in 'repair','driver','radio','awdl') {
                # A lost runtime driver directory can be rebuilt from the checked
                # repair tree, never from another installation or an external path.
                if ($dir -eq 'driver' -and ![IO.Directory]::Exists("$target\driver")) {
                    if (![IO.Directory]::Exists("$target\repair\driver")) { return 20 }
                    [void][IO.Directory]::CreateDirectory("$target\driver")
                }
                if (![IO.Directory]::Exists("$target\$dir")) { return 20 }
                Assert-Tree "$target\$dir"
            }
            foreach ($file in 'nekodrop-gpui.exe','nekodrop-engine.exe','qingdrop-engine.exe','setup-tap.ps1',
                               'nekodrop-plugin-host.exe','nekodrop-huaweishare.exe','nekodrop-flclash-link.exe',
                               'repair\driver\winawdl_regproxy.inf','repair\driver\winawdl_regproxy.cat','repair\driver\winawdl_regproxy.dll',
                               'repair\install.ps1','repair\tap-windows.exe','repair\shell\signtool.exe') {
                if (![IO.File]::Exists("$target\$file")) { return 20 }
                Assert-Private "$target\$file"
            }
            if ($action -eq 'Recover') {
                $prior = $script:retired.PathName
                Write-Host 'QINGDROP:ADAPTER'
                & "$PSHOME\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$target\repair\install.ps1" -Target $target -RepairService -CheckAdapter | Out-Host
                if ($LASTEXITCODE -ne 0) {
                    if ($LASTEXITCODE -eq 11) { return 11 }
                    return 1
                }
                if ((Get-CurrentAction) -ne 'Recover' -or $script:retired.PathName -ine $prior) { return 15 }
                # Change only the stale executable binding using the SCM. Never
                # touch an existing NekoDrop installation, driver or active task.
                $expected = '"{0}\nekodrop-engine.exe" service' -f $target
                [Microsoft.Win32.Registry]::SetValue("HKEY_LOCAL_MACHINE\$pendingKey",'RecoveryPending',$target)
                Write-Host 'QINGDROP:BIND'
                $changed = Invoke-CimMethod -InputObject $script:retired -MethodName Change -Arguments @{ PathName=$expected } -ErrorAction Stop
                if ($changed.ReturnValue -ne 0) { return 24 }
                if ((Get-CurrentAction) -ne 'Start') { return 15 }
            } elseif ($action -eq 'Resume') {
                if (!(Test-OwnBinding) -or (Get-CurrentAction) -ne 'Start') { return 15 }
            } elseif ((Get-CurrentAction) -ne 'Install') { return 15 }
            # The upstream installer repeats its own platform check before each
            # operation. Run it in a separate process to isolate trap/exit.
            & "$PSHOME\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$target\repair\install.ps1" -Target $target -Modules auto -RepairService | Out-Host
            if ($LASTEXITCODE -ne 0) {
                if ($LASTEXITCODE -in 11,12,3010) { return $LASTEXITCODE }
                return 25
            }
        }
        default { return 10 }
    }
    $service = Get-Service -Name NekoDropService -ErrorAction Stop
    try { $service.WaitForStatus('Running', [TimeSpan]::FromSeconds(25)) }
    finally { $service.Dispose() }
    if ((Get-CurrentAction) -ne 'Running') { return 1 }
    $key = $machine.OpenSubKey($pendingKey,$true)
    try { if ($key) { $key.DeleteValue('RecoveryPending',$false) } }
    finally { if ($key) { $key.Dispose() } }
    return 0
}

# Setup itself holds the installer mutex until the last wizard page.
# Never wait for that mutex from its own child. Both code paths take
# the same second lock before touching repair components.
$created = $false
$outer = $null
if (!$AfterSetup) {
    $outer = [Threading.Mutex]::new($true, 'Global\QingDropDesktopInstaller', [ref]$created)
    if (!$created) { $outer.Dispose(); exit 15 }
}
$created = $false
$guard = [Threading.Mutex]::new($true, 'Global\QingDropServiceRepair', [ref]$created)
try {
    if (!$created) { exit 15 }
    exit (Invoke-Repair)
} catch {
    Write-Host $_.Exception.Message
    exit 1
} finally {
    if ($created) { $guard.ReleaseMutex() }
    $guard.Dispose()
    if ($outer) { $outer.ReleaseMutex(); $outer.Dispose() }
}
