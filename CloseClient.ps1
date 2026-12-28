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
if ($Mode -eq 'SelfTest') {
    $f='D:\Apps\QingDrop\nekodrop-gpui.exe'
    if (!(Test-Client $f $f 1 1 'A' 'A') -or
        (Test-Client $f $f 1 2 'A' 'A') -or (Test-Client $f $f 1 1 'A' 'B') -or
        (Test-Client $f 'C:\NekoDrop\nekodrop-gpui.exe' 1 1 'A' 'A') -or
        (Test-Client $f 'D:\Apps\QingDrop\nekodrop-engine.exe' 1 1 'A' 'A') -or
        (Test-Client $f $f 0 0 'A' 'A') -or (Test-Client $f '' 1 1 'A' 'A')) {
        throw 'Installer client identity checks failed'
    }
    Write-Host 'QingDrop installer client matching checks passed.'
    exit 0
}

# A legacy build knows only the normal close request. Include its invisible
# tray anchor. WM_CLOSE is advisory and the installer waits for process exit.
function Request-LegacyClose([System.Diagnostics.Process]$App) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class QingDropClose {
    private delegate bool Visit(IntPtr window, IntPtr data);
    [DllImport("user32.dll")] static extern bool EnumWindows(Visit callback, IntPtr data);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
    [DllImport("user32.dll")] static extern bool PostMessageW(IntPtr hwnd, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll", CharSet=CharSet.Unicode, ExactSpelling=true)]
    private static extern int MessageBoxW(IntPtr parent, string text, string caption, uint style);
    [DllImport("user32.dll")] private static extern bool IsWindow(IntPtr hwnd);
    public static bool ConfirmLegacyExit(IntPtr parent) {
        if (parent == IntPtr.Zero || !IsWindow(parent)) return false;
        // Yes/No, warning icon, No focused by default.
        return MessageBoxW(parent,
            "旧版轻传仍在后台运行。要结束旧版轻传并继续安装吗？\r\n\r\n" +
            "正在传输的文件可能中断，暂存文件列表和未保存的设置会丢失。请先确认没有需要保留的任务。\r\n\r\n" +
            "选择「否」将暂停安装。",
            "轻传 QingDrop · 旧版尚未退出", 0x00000134) == 6;
    }
    public static void Request(System.Diagnostics.Process app) {
        EnumWindows(delegate(IntPtr h, IntPtr unused) {
            uint pid;
            if (GetWindowThreadProcessId(h, out pid) != 0 && pid == app.Id && !app.HasExited)
                PostMessageW(h, 0x0010, IntPtr.Zero, IntPtr.Zero);
            return true;
        }, IntPtr.Zero);
    }
}
'@
    [QingDropClose]::Request($App)
}

# Return 0 if the registered client is gone, 2 for a cooperative instance,
# 3 for a legacy instance, 4 for busy, 5 if the owner cannot be confirmed.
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
    if ($candidates.Count -ne 1) { exit 5 }
    $item=$candidates[0]
    $owner=Invoke-CimMethod -InputObject $item -MethodName GetOwnerSid
    if ($owner.ReturnValue -ne 0) { exit 5 }
    $client=[Diagnostics.Process]::GetProcessById($item.ProcessId)
    # Pin the handle before verifying the live image/session, including across PID reuse.
    $null=$client.Handle
    if ($client.HasExited) { exit 0 }
    if (!(Test-Client $image $client.MainModule.FileName $client.SessionId $session $owner.Sid $sid) -or
        [Math]::Abs(($client.StartTime - $item.CreationDate).TotalSeconds) -gt 1) { exit 5 }
    $legacy=![IO.File]::Exists([IO.Path]::Combine($dir,'CloseClient.ps1'))
    if ($Mode -eq 'Probe') {
        if ($client.WaitForExit(900)) { exit 0 }
        if ($legacy) { exit 3 }
        exit 2
    }
    if ($legacy -ne ($Mode -eq 'Legacy')) { exit 5 }
    if ($legacy) {
        Request-LegacyClose $client
    } else {
        # Existing same-user argument pipe. Never give its server an elevated impersonation token.
        $pipe=[IO.Pipes.NamedPipeClientStream]::new('.', "qingdrop-ui-$sid", [IO.Pipes.PipeDirection]::Out,
            [IO.Pipes.PipeOptions]::Asynchronous, [Security.Principal.TokenImpersonationLevel]::Identification)
        try {
            $pipe.Connect(1800)
            $stamp=[DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
            $bytes=[Text.Encoding]::UTF8.GetBytes("--qingdrop-setup-exit=$($client.Id):$stamp`n")
            if (!$pipe.WriteAsync($bytes,0,$bytes.Length).Wait(1800)) { exit 4 }
        } finally { $pipe.Dispose() }
    }
    if (!$client.WaitForExit(17500)) {
        # Never bypass the busy status of a cooperative client. The old UI
        # may have no remaining window. Keep its verified handle throughout.
        if (!$legacy -or $Mode -ne 'Legacy' -or $OwnerWindow -eq 0) { exit 4 }
        if ($client.HasExited) { exit 0 }
        if (![QingDropClose]::ConfirmLegacyExit([IntPtr]::new($OwnerWindow))) { exit 4 }
        if ($client.HasExited) { exit 0 }
        if (!(Test-Client $image $client.MainModule.FileName $client.SessionId $session $owner.Sid $sid)) { exit 5 }
        $client.Kill()
        if (!$client.WaitForExit(5000)) { exit 4 }
    }
    exit 0
} catch { exit 5 }
