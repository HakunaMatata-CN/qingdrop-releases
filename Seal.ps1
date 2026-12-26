# Public runners need only the recipient's public certificate.
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$release = Get-Content ./resolved.json -Raw | ConvertFrom-Json
if ($release.variant -eq 'Compare') {
    $stem = 'QingDrop_Compare_Windows_' + $release.version
    $guide = @"
对照测试版只增加一个轻传界面。请保留官方 NekoDrop $($release.version)，无需重复安装服务、驱动或网卡。
如果安装的是轻传完整包，不能直接叠加对照版。重装完整包前请先备份设置和传输记录。
1. 等待文件传完，从系统托盘退出 NekoDrop。关闭窗口后程序可能还在运行。
2. 运行 $stem.exe。在开始菜单中打开「轻传（对照测试）」。
3. 在原版和轻传各收发一次相同文件。切换前从托盘退出当前应用。两者共用配置、设备身份和历史记录。如原版已启用自定义主题，请先记下设置，恢复默认主题后再对照外观。
4. 开机启动、资源管理器右键、协议链接和更新由原版管理。请勿用对照版测试完整版安装或更新。
5. 更新或卸载原版前，先退出轻传，再从 Windows 已安装的应用中卸载「轻传（对照测试）」。升级后请使用对应版本的新对照包。
"@
} elseif ($release.variant -eq 'Build') {
    $stem = 'QingDrop_Windows_' + $release.version
    $guide = @"
这是完整安装包，会安装原版系统组件。无法与原版完整包并存。若要保留原版做对照，请使用 Compare 包。
请在没有安装 NekoDrop 的 Windows x64 设备上测试。更换完整包前请备份原有设置、配对信息及传输历史。
"@
} else { throw 'Unknown installer' }
$exe = "out/$stem.exe"
$hash = (Get-FileHash $exe -Algorithm SHA256).Hash.ToLowerInvariant()
if ((Get-Content "$exe.sha256" -Raw).Trim() -cne "$hash  $stem.exe") { throw 'Installer hash mismatch' }
@"
轻传 Windows $($release.version)  ·  内部测试包，未签名，未经正式发布

$guide
本软件基于 zheznanohana 及贡献者的 NekoDrop，属于非官方界面版。
原项目 https://github.com/zheznanohana/nekodrop
上游提交 $($release.sha)
轻传源码 https://github.com/HakunaMatata-CN/qingdrop-releases
对应源码、构建配置及许可证请见 source.zip。
"@ | Set-Content -LiteralPath '测试说明.txt' -Encoding utf8BOM
$zip = "$stem.zip"
Compress-Archive -LiteralPath @($exe,"$exe.sha256",'测试说明.txt','source.zip','LICENSE','GPUI.md','resolved.json') -DestinationPath $zip -CompressionLevel NoCompression
$ssl=(Get-Command openssl.exe -ErrorAction SilentlyContinue).Source
if (!$ssl) { $ssl='C:/Program Files/Git/usr/bin/openssl.exe' }
New-Item -ItemType Directory -Path sealed | Out-Null
& $ssl cms -encrypt -binary -aes-256-cbc -in $zip -out "sealed/$zip.cms" -outform DER test-recipient.pem
if ($LASTEXITCODE -or !(Test-Path "sealed/$zip.cms")) { throw 'Could not encrypt build artifact' }
$zipHash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLowerInvariant()
"$zipHash  $zip" | Set-Content -Encoding ascii -LiteralPath "sealed/$zip.sha256"
Write-Host "SHA256 $zipHash  $zip"
Get-FileHash "sealed/$zip.cms" -Algorithm SHA256 | Format-List
