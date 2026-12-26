[CmdletBinding()]
param([Parameter(Position = 0)][string]$Path)

$ErrorActionPreference = 'Stop'
$interactive = [string]::IsNullOrWhiteSpace($Path)
$limit = 512MB
$pattern = '\AQingDrop_(?:Compare_)?Windows_[0-9]+(?:\.[0-9]+){2,3}\.zip\.cms\z'

function Read-EntryBytes($Entry, [int]$MaxLength) {
    if ($Entry.Length -lt 1 -or $Entry.Length -gt $MaxLength) { throw '附件内的文件为空或过大。' }
    $stream = $Entry.Open()
    try {
        $reader = [IO.BinaryReader]::new($stream)
        $bytes = $reader.ReadBytes([int]$Entry.Length)
        if ($bytes.Length -ne $Entry.Length -or $stream.ReadByte() -ne -1) { throw '附件不完整，请重新下载。' }
        return ,$bytes
    } finally { $stream.Dispose() }
}

function Read-PlainZip([byte[]]$Data, [string]$KeyFile) {
    $flags = [Security.Cryptography.X509Certificates.X509KeyStorageFlags]::EphemeralKeySet
    if (-not $flags) { throw '当前系统不支持临时密钥，请安装 .NET Framework 4.8 或使用 PowerShell 7。' }
    try {
        $cert = [Security.Cryptography.X509Certificates.X509Certificate2]::new($KeyFile, [string]::Empty, $flags)
    } catch { throw '无法读取 QingDrop-Test.pfx，请检查密钥文件是否完整。' }
    try {
        if (-not $cert.HasPrivateKey) { throw '密钥文件缺少私钥。' }
        $cms = [Security.Cryptography.Pkcs.EnvelopedCms]::new()
        try { $cms.Decode($Data) } catch { throw '无法识别 CMS 文件，请重新下载附件。' }
        if ($cms.RecipientInfos.Count -ne 1 -or $cms.ContentEncryptionAlgorithm.Oid.Value -ne '2.16.840.1.101.3.4.1.42') {
            throw '此文件不是支持的轻传测试包。'
        }
        $recipient = $cms.RecipientInfos[0]
        if ($recipient.RecipientIdentifier.Value.SerialNumber -ine $cert.SerialNumber) {
            throw '密钥和测试包不匹配，请检查 QingDrop-Test.pfx。'
        }
        $keys = [Security.Cryptography.X509Certificates.X509Certificate2Collection]::new($cert)
        try {
            $cms.Decrypt($recipient, $keys)
            return ,$cms.ContentInfo.Content
        } catch {
            if ($PSVersionTable.PSEdition -ne 'Desktop') { throw '解密失败，请检查密钥和测试包。' }
        }

        # Windows PowerShell 的旧版 CMS 接口有时无法直接使用临时私钥。
        # 只接受本项目 OpenSSL 生成的单收件人 RSA / AES-256-CBC 格式。
        $rsa = $null
        $aes = $null
        $decryptor = $null
        $session = $null
        try {
            $iv = $cms.ContentEncryptionAlgorithm.Parameters
            if ($recipient.KeyEncryptionAlgorithm.Oid.Value -ne '1.2.840.113549.1.1.1' -or
                $iv.Length -ne 18 -or $iv[0] -ne 4 -or $iv[1] -ne 16) { throw '格式错误' }
            $rsa = [Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($cert)
            $session = $rsa.Decrypt($recipient.EncryptedKey, [Security.Cryptography.RSAEncryptionPadding]::Pkcs1)
            if ($session.Length -ne 32) { throw '密钥长度错误' }
            $aes = [Security.Cryptography.Aes]::Create()
            $decryptor = $aes.CreateDecryptor($session, [byte[]]$iv[2..17])
            $encrypted = $cms.ContentInfo.Content
            return ,$decryptor.TransformFinalBlock($encrypted, 0, $encrypted.Length)
        } catch { throw '解密失败，请核对附件和密钥，或改用 PowerShell 7。' }
        finally {
            if ($null -ne $session) { [Array]::Clear($session, 0, $session.Length) }
            if ($decryptor) { $decryptor.Dispose() }
            if ($aes) { $aes.Dispose() }
            if ($rsa) { $rsa.Dispose() }
        }
    } finally { $cert.Dispose() }
}

try {
    if ($interactive) {
        Add-Type -AssemblyName System.Windows.Forms
        $picker = [Windows.Forms.OpenFileDialog]::new()
        try {
            $picker.Title = '请选择轻传测试附件 ZIP 或已解压的 CMS 文件'
            $picker.Filter = '轻传测试附件 (*.zip;*.cms)|*.zip;*.cms'
            $picker.RestoreDirectory = $true
            if ($picker.ShowDialog() -ne [Windows.Forms.DialogResult]::OK) { return }
            $Path = $picker.FileName
        } finally { $picker.Dispose() }
    }
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    if ($PSVersionTable.PSEdition -eq 'Desktop') {
        Add-Type -AssemblyName System.Security
    } else {
        Add-Type -AssemblyName System.Security.Cryptography.Pkcs
    }
    $keyPath = Join-Path $PSScriptRoot 'QingDrop-Test.pfx'
    if (-not [IO.File]::Exists($keyPath)) { throw '请把专用密钥 QingDrop-Test.pfx 放在 Unlock.ps1 同一文件夹中。' }
    $item = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
    if ($item -isnot [IO.FileInfo]) { throw '找不到所选附件。' }
    if ($item.Extension -ieq '.zip') {
        try { $archive = [IO.Compression.ZipFile]::OpenRead($item.FullName) }
        catch { throw '不能打开 ZIP，请重新下载测试附件。' }
        try {
            $files = @($archive.Entries | Where-Object { $_.Name })
            $payloads = @($files | Where-Object { $_.FullName -cmatch $pattern })
            if ($files.Count -ne 2 -or $payloads.Count -ne 1) { throw '请选取原始附件 ZIP，内含一个加密文件和一份校验清单。' }
            $name = [IO.Path]::GetFileNameWithoutExtension($payloads[0].Name)
            $manifest = $archive.GetEntry($name + '.sha256')
            if (-not $manifest) { throw '附件中缺少同名 .sha256 校验清单。' }
            $rawHash = Read-EntryBytes $manifest 1024
            $cipher = Read-EntryBytes $payloads[0] $limit
        } finally { $archive.Dispose() }
    } elseif ($item.Name -cmatch $pattern) {
        $name = $item.BaseName
        $manifest = Get-Item -LiteralPath (Join-Path $item.DirectoryName ($name + '.sha256')) -ErrorAction SilentlyContinue
        if ($manifest -isnot [IO.FileInfo]) { throw '请把同名 .sha256 清单放在 CMS 文件旁。' }
        if ($manifest.Length -gt 1024 -or $item.Length -gt $limit) { throw '附件过大，请检查所选文件。' }
        $rawHash = [IO.File]::ReadAllBytes($manifest.FullName)
        $cipher = [IO.File]::ReadAllBytes($item.FullName)
    } else { throw '请选择原始附件 ZIP 或原名以 .zip.cms 结尾的轻传测试包。' }

    $dest = Join-Path $item.DirectoryName $name
    if (Test-Path -LiteralPath $dest) { throw "同名文件已存在，已停止。请先移走或重命名 $name。" }
    $line = [Text.Encoding]::UTF8.GetString($rawHash).TrimStart([char]0xFEFF)
    $format = '\A([0-9A-Fa-f]{64})  ' + [regex]::Escape($name) + '(?:\r?\n)?\z'
    if ($line -cnotmatch $format) { throw '校验清单格式不正确或文件名不匹配。' }
    $expected = $Matches[1]
    $plain = Read-PlainZip $cipher $keyPath
    $hasher = [Security.Cryptography.SHA256]::Create()
    try { $actual = [BitConverter]::ToString($hasher.ComputeHash($plain)).Replace('-', '') }
    finally { $hasher.Dispose() }
    if ($actual -ine $expected) { throw 'SHA-256 校验失败，未写入文件。请重新下载完整附件。' }
    try {
        $buffer = [IO.MemoryStream]::new($plain, $false)
        try {
            $zip = [IO.Compression.ZipArchive]::new($buffer, [IO.Compression.ZipArchiveMode]::Read)
            try { if (-not $zip.Entries.Count) { throw '空 ZIP' } } finally { $zip.Dispose() }
        } finally { $buffer.Dispose() }
    } catch { throw '解密结果不是有效的 ZIP，未写入文件。' }
    $output = [IO.File]::Open($dest, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
    try {
        try { $output.Write($plain, 0, $plain.Length) } finally { $output.Dispose() }
    } catch {
        [IO.File]::Delete($dest)
        throw '无法写入 ZIP，请检查磁盘空间和文件夹权限。'
    }
    $message = "SHA-256 校验通过，文件已保存至 $dest"
    if ($interactive) { [void][Windows.Forms.MessageBox]::Show($message, '轻传测试包') }
    Write-Output $message
} catch {
    $message = $_.Exception.Message
    if ($interactive -and ('System.Windows.Forms.MessageBox' -as [type])) {
        [void][Windows.Forms.MessageBox]::Show($message, '轻传测试包')
    }
    throw
}
