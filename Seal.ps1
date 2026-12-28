# Public runners need only the recipient's public certificate.
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$release = Get-Content ./resolved.json -Raw | ConvertFrom-Json
if ($release.variant -ne 'Build') { throw 'Unknown installer' }
$stem = 'QingDrop_Windows_' + $release.version
$guide = @"
等文件传完后，从系统托盘退出当前程序，双击 $stem.exe 安装。首次安装可选择目录，更新时沿用已安装位置。
轻传与 NekoDrop 可以按任意顺序安装，版本无需相同。切换前请从托盘退出当前应用。
两边各自保留设置、历史和更新。AirDrop 使用同一套系统服务和驱动。
如卸载原版后 AirDrop 不可用，请重新运行轻传安装程序修复系统组件。
"@
$exe = "out/$stem.exe"
$hash = (Get-FileHash $exe -Algorithm SHA256).Hash.ToLowerInvariant()
if ((Get-Content "$exe.sha256" -Raw).Trim() -cne "$hash  $stem.exe") { throw 'Installer hash mismatch' }
@"
轻传 Windows $($release.version)  ·  内部测试包，未签名，未经正式发布

$guide
轻传是基于 zheznanohana 及贡献者的 NekoDrop 适配单窗口界面的非官方客户端。
原项目 https://github.com/zheznanohana/nekodrop
上游提交 $($release.sha)
轻传源码 https://github.com/HakunaMatata-CN/qingdrop-releases
对应源码、构建配置及许可证请见 source.zip。
"@ | Set-Content -LiteralPath '测试说明.txt' -Encoding utf8BOM
$zip = "$stem.zip"
# Keep the notice, inventory and license in sync with this exact installer.
$inputs = @($exe,"$exe.sha256",'测试说明.txt','source.zip','LICENSE','resolved.json',
    'U/build/stage/licenses/GPUI.md','U/build/stage/licenses/GPUI-dependencies.csv',
    'U/build/stage/licenses/GPUI-LICENSE-APACHE.txt')
if ($env:GITHUB_ACTIONS -eq 'true' -and !(Test-Path -LiteralPath './previews')) {
    & ./Capture.ps1
    if (Test-Path -LiteralPath './previews') {
        $floatDir = Join-Path $env:RUNNER_TEMP 'qd-float'
        if (Test-Path -LiteralPath $floatDir) {
            foreach ($file in 'float-direct.png','float-search.png','float-multi.png','float-staged.png') {
                $path = Join-Path $floatDir $file
                if (Test-Path -LiteralPath $path -PathType Leaf) { $inputs += $path }
            }
        }
        foreach ($view in 'send','devices-mixed','devices-other','devices-more','saved-toast','radar-start','radar-end','receive','history','settings','about','near','empty','queue','wifi','active','store','dark','plugins','mcp','receive-dark','settings-dark','notes','targets','radar-long','saved','network','apple','sharing','hardware','notice','notice-light','modes-dark','modes-demand') {
            $picture = "./previews/$view.png"
            if (Test-Path -LiteralPath $picture -PathType Leaf) { $inputs += $picture }
        }
    }
}
Compress-Archive -LiteralPath $inputs -DestinationPath $zip -CompressionLevel NoCompression
$ssl=(Get-Command openssl.exe -ErrorAction SilentlyContinue).Source
if (!$ssl) { $ssl='C:/Program Files/Git/usr/bin/openssl.exe' }
New-Item -ItemType Directory -Path sealed | Out-Null
& $ssl cms -encrypt -binary -aes-256-cbc -in $zip -out "sealed/$zip.cms" -outform DER test-recipient.pem
if ($LASTEXITCODE -or !(Test-Path "sealed/$zip.cms")) { throw 'Could not encrypt build artifact' }
$zipHash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLowerInvariant()
"$zipHash  $zip" | Set-Content -Encoding ascii -LiteralPath "sealed/$zip.sha256"
Write-Host "SHA256 $zipHash  $zip"
Get-FileHash "sealed/$zip.cms" -Algorithm SHA256 | Format-List

# The dedicated recipient above is always sufficient. Provide a separate,
# short-lived review envelope only for this pinned upstream on a push.
if ($env:GITHUB_EVENT_NAME -eq 'push' -and $release.sha -eq '76aaf436dff17bff7fb0eab5b88f04bd7f7ea6d6' -and
    (Get-FileHash -Algorithm SHA256 ./delivery.pem).Hash -eq '5cc9048ecbffdef80f763a2fc0f6320a152cff24c3a1eae60dda6d941edce765') {
    New-Item -ItemType Directory -Path handoff | Out-Null
    & $ssl cms -encrypt -binary -aes-256-cbc -in $zip -out "handoff/$zip.cms" -outform DER delivery.pem
    if ($LASTEXITCODE -or !(Test-Path "handoff/$zip.cms")) { throw 'Could not encrypt review copy' }
    Copy-Item -LiteralPath "sealed/$zip.sha256" -Destination handoff/
}
