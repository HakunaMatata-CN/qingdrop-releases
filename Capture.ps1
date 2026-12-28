#requires -Version 7.2
# Optional QingDrop GPUI smoke check. Only trusted, staged --demo windows can
# be rendered. A headless runner or a blank DirectComposition frame is a skip.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$client = Join-Path $root 'U/build/stage/nekodrop.exe'
$output = Join-Path $root 'previews'
if (!$IsWindows) { Write-Host 'SKIPPED previews: Windows desktop required'; return }
if (!(Test-Path -LiteralPath $client -PathType Leaf)) { Write-Host 'SKIPPED previews: no staged client'; return }
if (Test-Path -LiteralPath $output) { Write-Host 'SKIPPED previews: output directory already exists'; return }
try {
    Add-Type -AssemblyName System.Drawing.Common
    if (!('QingDropUI.Preview' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
namespace QingDropUI {
    public static class Preview {
        [StructLayout(LayoutKind.Sequential)]
        struct Rect { public int Left, Top, Right, Bottom; }
        [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint owner);
        [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr hwnd);
        [DllImport("user32.dll")] static extern bool IsIconic(IntPtr hwnd);
        [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr hwnd, out Rect r);
        [DllImport("user32.dll", CharSet=CharSet.Unicode)]
        static extern int GetWindowText(IntPtr hwnd, StringBuilder text, int capacity);
        [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr hwnd, IntPtr dc, uint flags);

        public static int[] Size(IntPtr hwnd, uint expected) {
            uint owner;
            Rect r;
            if (hwnd == IntPtr.Zero || GetWindowThreadProcessId(hwnd, out owner) == 0 ||
                owner != expected || !IsWindowVisible(hwnd) || IsIconic(hwnd) ||
                !GetClientRect(hwnd, out r)) return null;
            var title = new StringBuilder(256);
            if (GetWindowText(hwnd, title, title.Capacity) == 0 ||
                title.ToString().IndexOf("GPUI", StringComparison.Ordinal) < 0) return null;
            int width = r.Right - r.Left, height = r.Bottom - r.Top;
            if (width < 420 || height < 360 || width > 4096 || height > 4096) return null;
            return new [] {width, height};
        }

        public static bool Render(IntPtr hwnd, uint expected, IntPtr dc, int width, int height) {
            int[] actual = Size(hwnd, expected);
            if (actual == null || actual[0] != width || actual[1] != height) return false;
            // PW_CLIENTONLY | PW_RENDERFULLCONTENT. No screen or desktop fallback.
            return PrintWindow(hwnd, dc, 3u);
        }
    }
}
'@
    }
} catch {
    Write-Host 'SKIPPED previews: Windows drawing APIs unavailable'
    return
}

function Save-DemoFrame([Diagnostics.Process]$Process, [string]$Destination) {
    $Process.Refresh()
    if ($Process.HasExited) { return $false }
    $window = $Process.MainWindowHandle
    $size = [QingDropUI.Preview]::Size($window, $Process.Id)
    if (!$size -or !$Process.Responding) { return $false }
    $bitmap = [Drawing.Bitmap]::new($size[0], $size[1], [Drawing.Imaging.PixelFormat]::Format32bppRgb)
    try {
        $surface = [Drawing.Graphics]::FromImage($bitmap)
        try {
            $dc = $surface.GetHdc()
            try { $drawn = [QingDropUI.Preview]::Render($window, $Process.Id, $dc, $size[0], $size[1]) }
            finally { $surface.ReleaseHdc($dc) }
        } finally { $surface.Dispose() }
        if (!$drawn -or $Process.HasExited) { return $false }
        # PrintWindow can return just the lower tiles of a DirectComposition
        # frame. Defer the image when any edge band is still uniformly black.
        foreach ($row in @(15, [int]($size[1] / 2), ($size[1] - 16))) {
            $visible = 0
            for ($col = 16; $col -lt $size[0] - 16; $col += 16) {
                $pixel = $bitmap.GetPixel($col, $row)
                if ($pixel.R + $pixel.G + $pixel.B -gt 24) { $visible++ }
            }
            if ($visible -lt 5) { return $false }
        }
        # Ignore the caption and outer frame. Require a populated body rather
        # than a blank GPU surface with a thin border or title.
        $colors = [Collections.Generic.HashSet[int]]::new()
        $bright = 0
        $dark = 255
        $changes = 0
        $step = [Math]::Max(2, [int]($size[0] / 160))
        for ($y = [int]($size[1] * 0.12); $y -lt $size[1] - 16; $y += $step) {
            $last = -1
            for ($x = 16; $x -lt $size[0] - 16; $x += $step) {
                $c = $bitmap.GetPixel($x, $y)
                [void]$colors.Add($c.ToArgb())
                $luma = [int]((299 * $c.R + 587 * $c.G + 114 * $c.B) / 1000)
                if ($luma -lt $dark) { $dark = $luma }
                if ($luma -gt $bright) { $bright = $luma }
                if ($last -ge 0 -and [Math]::Abs($luma - $last) -gt 24) { $changes++ }
                $last = $luma
            }
        }
        if ($colors.Count -lt 10 -or $bright - $dark -lt 42 -or $changes -lt 18) { return $false }
        $bitmap.Save($Destination, [Drawing.Imaging.ImageFormat]::Png)
        return $true
    } finally { $bitmap.Dispose() }
}

$pages = [ordered]@{
    'notes' = '--settings --about-panel --notes-open --dark'
    'targets' = '--settings --bottom-panel --dark'
    'radar-long' = '--near-panel --one-peer --long-peer --dark'
    'saved' = '--wifi --saved-panel --dark'
    'network' = '--settings --network-panel'
    'apple' = '--settings --apple-panel'
    'sharing' = '--settings --sharing-panel'
    'hardware' = '--settings --hardware-panel'
    'notice' = '--empty --notice-panel --dark'
    'notice-light' = '--empty --notice-panel'
    'modes-dark' = '--settings --network-panel --dark'
    'modes-demand' = '--settings --network-panel --demand-demo --dark'
    'devices-mixed' = '--no-files --devices-mixed --dark'
    'devices-other' = '--no-files --devices-other'
    'devices-more' = '--no-files --devices-more --dark'
    'saved-toast' = '--settings --saved-toast --dark'
    'radar-start' = '--near-panel --long-peer --scroll-peer --dark'
    'radar-end' = '--near-panel --long-peer --scroll-peer --scroll-end --dark'
    'send' = '--no-files'
    'empty' = '--empty'
    'near' = '--near-panel'
    'queue' = ''
    'about' = '--settings --about-panel'
    'support' = '--settings --about-panel --bottom-panel --dark --no-service-demo'
    'repair' = '--wifi --no-service-demo --dark'
    'repair-shortcut' = '--empty --no-service-demo --dark'
    'wifi' = '--wifi'
    'active' = '--receiving'
    'store' = '--store'
    'plugins' = '--modules'
    'mcp' = '--mcp-page'
    'receive-dark' = '--receive-panel --dark'
    'settings-dark' = '--settings --dark'
    'dark' = '--no-files --dark'
    'receive' = '--receive-panel'
    'history' = '--history'
    'settings' = '--settings'
}
$done = 0
$seen = @{}
$sandbox = Join-Path ([IO.Path]::GetTempPath()) ('qingdrop-demo-' + [Guid]::NewGuid().ToString('N'))
try {
    [IO.Directory]::CreateDirectory($sandbox) | Out-Null
    foreach ($view in $pages.Keys) {
        $proc = $null
        $tempImage = Join-Path $sandbox "$view.png"
        try {
            $info = [Diagnostics.ProcessStartInfo]::new()
            $info.FileName = $client
            $info.WorkingDirectory = Split-Path -Parent $client
            $info.UseShellExecute = $false
            $info.ArgumentList.Add('--demo')
            $info.ArgumentList.Add('--locale=zh')
            if ($pages[$view]) { foreach ($arg in ($pages[$view] -split ' ')) { $info.ArgumentList.Add($arg) } }
            foreach ($key in 'TEMP','TMP','LOCALAPPDATA','APPDATA','USERPROFILE') {
                $info.Environment[$key] = $sandbox
            }
            $proc = [Diagnostics.Process]::Start($info)
            $clock = [Diagnostics.Stopwatch]::StartNew()
            $captured = $false
            while (!$proc.HasExited -and $clock.Elapsed.TotalSeconds -lt 12) {
                $proc.Refresh()
                if ($proc.MainWindowHandle -ne [IntPtr]::Zero) {
                    Start-Sleep -Milliseconds 750
                    if (Save-DemoFrame $proc $tempImage) { $captured = $true; break }
                }
                Start-Sleep -Milliseconds 250
            }
            if (!$captured) {
                $reason = if ($proc.HasExited) { "demo exited with code $($proc.ExitCode)" }
                          else { 'no visible client or blank GPU surface' }
                Write-Host "SKIPPED preview $view ($reason)"
                continue
            }
            $hash = (Get-FileHash -LiteralPath $tempImage -Algorithm SHA256).Hash
            if ($seen.ContainsKey($hash)) {
                Write-Host "SKIPPED preview $view (same image as $($seen[$hash]))"
                continue
            }
            if ($done -eq 0) { New-Item -ItemType Directory -Path $output | Out-Null }
            $destination = Join-Path $output "$view.png"
            [IO.File]::Copy($tempImage, $destination, $false)
            $seen[$hash] = $view
            $done++
            Write-Host "PASS preview $view.png SHA256 $hash"
        } catch {
            Write-Host "SKIPPED preview $view ($($_.Exception.GetType().Name))"
        } finally {
            if ($proc) {
                try {
                    if (!$proc.HasExited) {
                        [void]$proc.CloseMainWindow()
                        if (!$proc.WaitForExit(1800)) { $proc.Kill(); [void]$proc.WaitForExit(3000) }
                    }
                } catch {
                    if (!$proc.HasExited) { $proc.Kill(); [void]$proc.WaitForExit(3000) }
                } finally { $proc.Dispose() }
            }
        }
    }
} catch {
    Write-Host "SKIPPED previews ($($_.Exception.GetType().Name))"
} finally {
    if (Test-Path -LiteralPath $sandbox) { Remove-Item -LiteralPath $sandbox -Recurse -Force -ErrorAction SilentlyContinue }
}
Write-Host "QingDrop preview frames: $done of $($pages.Count)"
