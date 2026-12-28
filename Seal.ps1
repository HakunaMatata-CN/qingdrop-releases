# Public runners need only the recipient's public certificate.
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$release = Get-Content ./resolved.json -Raw | ConvertFrom-Json
if ($release.variant -ne 'Build') { throw 'Unknown installer' }
$stem = 'QingDrop_Windows_' + $release.version
$guide = @"
双击 $stem.exe 安装。安装前请先保存设置，并确认所有文件均已传输完成。
服务缺失时，打开轻传按提示选择「安装服务」，或稍后从「Wi-Fi」页进入。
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
$inputs = @($exe,"$exe.sha256",'测试说明.txt','source.zip','LICENSE','GPUI.md','resolved.json')
if ($env:GITHUB_ACTIONS -eq 'true' -and !(Test-Path -LiteralPath './previews')) {
    foreach ($view in 'folder','tasks','ready','finished') {
        $snap = Join-Path $env:RUNNER_TEMP "wizard-$view.bmp"
        if (Test-Path -LiteralPath $snap -PathType Leaf) { $inputs += $snap }
    }
    & ./Capture.ps1
    if (Test-Path -LiteralPath './previews') {
        $floatDir = Join-Path $env:RUNNER_TEMP 'qd-float'
        if (Test-Path -LiteralPath $floatDir) {
            foreach ($file in 'float-direct.png','float-search.png','float-multi.png','float-staged.png') {
                $path = Join-Path $floatDir $file
                if (Test-Path -LiteralPath $path -PathType Leaf) { $inputs += $path }
            }
        }
        foreach ($view in 'support','repair','repair-shortcut','send','devices-mixed','devices-other','devices-more','saved-toast','radar-start','radar-end','receive','history','settings','about','near','empty','queue','wifi','active','store','dark','plugins','mcp','receive-dark','settings-dark','notes','targets','radar-long','saved','network','apple','sharing','hardware','notice','notice-light','modes-dark','modes-demand') {
            $picture = "./previews/$view.png"
            if (Test-Path -LiteralPath $picture -PathType Leaf) { $inputs += $picture }
        }
    }
}
Compress-Archive -LiteralPath $inputs -DestinationPath $zip -CompressionLevel NoCompression
$ssl=(Get-Command openssl.exe -ErrorAction SilentlyContinue).Source
if (!$ssl) { $ssl='C:/Program Files/Git/usr/bin/openssl.exe' }
New-Item -ItemType Directory -Path sealed | Out-Null
& $ssl cms -encrypt -binary -aes-256-cbc -in $zip -out "sealed/$zip.cms" -outform DER test-recipient.pem delivery.pem
if ($LASTEXITCODE -or !(Test-Path "sealed/$zip.cms")) { throw 'Could not encrypt build artifact' }
$zipHash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLowerInvariant()
"$zipHash  $zip" | Set-Content -Encoding ascii -LiteralPath "sealed/$zip.sha256"
Write-Host "SHA256 $zipHash  $zip"
Get-FileHash "sealed/$zip.cms" -Algorithm SHA256 | Format-List
