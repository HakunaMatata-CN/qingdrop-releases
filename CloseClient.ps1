#requires -Version 5.1
# SPDX-License-Identifier: GPL-2.0-only
# QingDrop 2026-12-28. Never stop a process by name, never touch a service.
[CmdletBinding()]
param([ValidateSet('Probe','Request','Legacy','SelfTest')][string]$Mode='Probe', [long]$OwnerWindow=0)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$env:PSModulePath = "$PSHOME\Modules"

function Test-Client([string]$Expected, [string]$Image, [int]$Session, [int]$Current, [string]$Owner, [string]$Sid) {
    return ($Session -eq $Current -and $Session -gt 0 -and $Owner -and $Owner -eq $Sid -and
            $Expected -and $Image -and [string]::Equals($Expected,$Image,[StringComparison]::OrdinalIgnoreCase))
}

# Use the exact GPUI single-instance format. In particular, do not let
# PowerShell treat a colon following a variable as a scope qualifier.
function Send-SetupExit([string]$PipeName, [int]$ClientId, [int]$TimeoutMs) {
    # 0 sent, 1 no listener, 2 write failure or uncertain delivery.
    # Do not allow the server to impersonate the elevated caller.
    $pipe = [System.IO.Pipes.NamedPipeClientStream]::new(
        '.', $PipeName, [System.IO.Pipes.PipeDirection]::Out,
        [System.IO.Pipes.PipeOptions]::Asynchronous,
        [System.Security.Principal.TokenImpersonationLevel]::Identification)
    try {
        try { $pipe.Connect($TimeoutMs) }
        catch [System.TimeoutException] { return 1 }
        $seconds = [long][Math]::Floor(([DateTime]::UtcNow.Ticks - 621355968000000000L) / 10000000.0)
        $line = [string]::Format([Globalization.CultureInfo]::InvariantCulture,
            '--qingdrop-setup-exit={0}:{1}', $ClientId, $seconds)
        $bytes = [Text.Encoding]::UTF8.GetBytes($line + "`n")
        # BeginWrite and EndWrite work on the Windows PowerShell 5.1 CLR,
        # including machines with older .NET Framework overload sets.
        $pending = $pipe.BeginWrite($bytes, 0, $bytes.Length, $null, $null)
        $signal = $pending.AsyncWaitHandle
        try {
            if (!$signal.WaitOne($TimeoutMs)) { return 2 }
            $pipe.EndWrite($pending)
            return 0
        } finally { $signal.Close() }
    } finally { $pipe.Dispose() }
}

function Test-Instance([Diagnostics.Process]$AppProcess, [string]$ExpectedPath,
                       [int]$UserSession, [string]$UserSid) {
    if ($AppProcess.HasExited) { return $false }
    $instance = Get-CimInstance -ClassName Win32_Process -Filter ("ProcessId={0}" -f $AppProcess.Id)
    if (!$instance -or $instance.ExecutablePath -ine $ExpectedPath -or
        $instance.SessionId -ne $UserSession) { return $false }
    $owner = Invoke-CimMethod -InputObject $instance -MethodName GetOwnerSid
    if ($owner.ReturnValue -ne 0 -or $AppProcess.HasExited) { return $false }
    if ([Math]::Abs(($AppProcess.StartTime - $instance.CreationDate).TotalSeconds) -gt 1) { return $false }
    return (Test-Client $ExpectedPath $AppProcess.MainModule.FileName $AppProcess.SessionId $UserSession $owner.Sid $UserSid)
}

# Only a verified legacy instance or a missing pipe listener may reach
# this dialog. A delivered request that times out can mean active work.
function Confirm-RemainingClient([bool]$OldVersion) {
    if (!$OwnerWindow -or ![Environment]::UserInteractive) { return $false }
    Add-Type -AssemblyName System.Windows.Forms
    $reason = if ($OldVersion) { '旧版轻传仍在运行。' } else { '未能连接轻传的退出通道。' }
    $question = $reason + "要结束轻传并继续安装吗？`r`n`r`n" +
        "强制结束会中断传输，丢失暂存列表和未保存的设置。请先确认没有需要保留的任务。`r`n`r`n" +
        '选择「否」将暂停安装。'
    $answer = [System.Windows.Forms.MessageBox]::Show(
        $question, '轻传 QingDrop · 确认关闭', [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Warning, [System.Windows.Forms.MessageBoxDefaultButton]::Button2,
        [System.Windows.Forms.MessageBoxOptions]::DefaultDesktopOnly)
    return ($answer -eq [System.Windows.Forms.DialogResult]::Yes)
}

if ($Mode -eq 'SelfTest') {
    $f='D:\Apps\QingDrop\nekodrop-gpui.exe'
    if (!(Test-Client $f $f 1 1 'A' 'A') -or
        (Test-Client $f $f 1 2 'A' 'A') -or (Test-Client $f $f 1 1 'A' 'B') -or
        (Test-Client $f 'C:\NekoDrop\nekodrop-gpui.exe' 1 1 'A' 'A') -or
        (Test-Client $f 'D:\Apps\QingDrop\nekodrop-engine.exe' 1 1 'A' 'A') -or
        (Test-Client $f $f 0 0 'A' 'A') -or (Test-Client $f '' 1 1 'A' 'A')) {
        throw 'Installer client identity checks failed'
    }

    # Exercise actual framework overloads and bytes with a disposable local
    # endpoint. No discovery of an installed app or real exit request.
    $name = 'QingDrop-Setup-Test-' + [Guid]::NewGuid().ToString('N')
    $server = [System.IO.Pipes.NamedPipeServerStream]::new(
        $name, [System.IO.Pipes.PipeDirection]::In, 1, [System.IO.Pipes.PipeTransmissionMode]::Byte,
        [System.IO.Pipes.PipeOptions]::Asynchronous, 4096, 0)
    try {
        $connection = $server.BeginWaitForConnection($null, $null)
        if ((Send-SetupExit $name 12345 3000) -ne 0) { throw 'Exit request not sent' }
        if (!$connection.AsyncWaitHandle.WaitOne(3000)) { throw 'No test connection' }
        $server.EndWaitForConnection($connection)
        $buffer = [byte[]]::new(256)
        $read = $server.Read($buffer, 0, $buffer.Length)
        $line = [Text.Encoding]::UTF8.GetString($buffer, 0, $read)
        $received = [regex]::Match($line, '\A--qingdrop-setup-exit=12345:([0-9]{10})\n\z')
        if (!$received.Success) { throw 'Bad exit request' }
        $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
        if ([Math]::Abs([long]$received.Groups[1].Value - $now) -gt 4) { throw 'Bad exit timestamp' }
    } finally { $server.Dispose() }
    if ((Send-SetupExit $name 12345 180) -ne 1) { throw 'Disconnected pipe did not time out' }
    $me = [Diagnostics.Process]::GetCurrentProcess()
    try {
        $account = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        # A CI worker may be in session zero, which must never be accepted.
        if ((Test-Instance $me $me.MainModule.FileName $me.SessionId $account) -ne ($me.SessionId -gt 0)) {
            throw 'Unexpected process owner check result'
        }
    } finally { $me.Dispose() }
    Write-Host 'QingDrop installer process identity and pipe loopback checks passed.'
    exit 0
}

# 0 not running; 2 cooperative; 3 legacy; 4 still busy; 5 identity failure;
# 6 IPC failure; 7 close failed; 8 multiple clients; 9 version changed;
# 11 user declined. The installer checks both shared mutexes again.
$client = $null
$failure = 5
try {
    if (![Environment]::Is64BitProcess) { exit 5 }
    $key=[Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\QingDropDesktop')
    if (!$key) { exit 5 }
    try {
        if ($key.GetValueKind('Path') -ne [Microsoft.Win32.RegistryValueKind]::String) { exit 5 }
        $dir=[string]$key.GetValue('Path')
    } finally { $key.Dispose() }
    if ($dir -notmatch '^[A-Za-z]:\\[^\\]' -or [IO.Path]::GetFullPath($dir) -ine $dir) { exit 5 }
    for ($d=[IO.DirectoryInfo]::new($dir); $null -ne $d; $d=$d.Parent) {
        if (!$d.Exists -or ($d.Attributes -band [IO.FileAttributes]::ReparsePoint)) { exit 5 }
    }
    $image=[IO.Path]::Combine($dir,'nekodrop-gpui.exe')
    if (![IO.File]::Exists($image) -or ![IO.File]::Exists([IO.Path]::Combine($dir,'qingdrop-engine.exe'))) { exit 5 }
    $session=[Diagnostics.Process]::GetCurrentProcess().SessionId
    $sid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $candidates=@(Get-CimInstance -ClassName Win32_Process -Filter "Name='nekodrop-gpui.exe' AND SessionId=$session" |
        Where-Object { $_.ExecutablePath -ieq $image })
    if (!$candidates.Count) { exit 0 }
    if ($candidates.Count -ne 1) { exit 8 }
    $client = [Diagnostics.Process]::GetProcessById($candidates[0].ProcessId)
    # Hold a handle throughout discovery, confirmation and final verification.
    $null = $client.Handle
    if ($client.HasExited) { exit 0 }
    if (!(Test-Instance $client $image $session $sid)) { exit 5 }
    $marker = [IO.Path]::Combine($dir,'CloseClient.ps1')
    $legacy = ![IO.File]::Exists($marker)
    if ($Mode -eq 'Probe') {
        if ($client.WaitForExit(900)) { exit 0 }
        if ($legacy) { exit 3 }
        exit 2
    }
    if ($legacy -ne ($Mode -eq 'Legacy')) { exit 9 }
    if ($legacy) {
        # No Add-Type C# compilation or window enumeration. The tray may
        # remain after the primary window is closed. Require confirmation.
        $failure = 7
        if ($client.CloseMainWindow()) {
            if ($client.WaitForExit(5000)) { exit 0 }
        } elseif ($client.WaitForExit(1400)) { exit 0 }
    } else {
        $failure = 6
        $status = Send-SetupExit ('qingdrop-ui-' + $sid) $client.Id 3500
        if ($status -eq 0) {
            if ($client.WaitForExit(17500)) { exit 0 }
            exit 4
        }
        if ($client.WaitForExit(2000)) { exit 0 }
        if ($status -ne 1) { exit 6 }
        # Allow time for background teardown. Retry once if the initial
        # connection was never made, not after a potentially delivered write.
        $status = Send-SetupExit ('qingdrop-ui-' + $sid) $client.Id 2500
        if ($status -eq 0) {
            if ($client.WaitForExit(17500)) { exit 0 }
            exit 4
        }
        if ($status -ne 1) { exit 6 }
    }
    if ($client.HasExited) { exit 0 }
    $failure = 5
    if (!(Test-Instance $client $image $session $sid)) { exit 5 }
    $failure = 7
    if (!(Confirm-RemainingClient $legacy)) { exit 11 }
    if ($client.HasExited) { exit 0 }
    $failure = 5
    if (!(Test-Instance $client $image $session $sid)) { exit 5 }
    if ($legacy -eq [IO.File]::Exists($marker)) { exit 9 }
    $failure = 7
    $client.Kill()
    if (!$client.WaitForExit(5000)) { exit 7 }
    exit 0
} catch {
    if ($null -ne $client -and $client.HasExited) { exit 0 }
    exit $failure
} finally {
    if ($null -ne $client) { $client.Dispose() }
}
