# Encrypt the test build to the test recipient. Never print or upload the plaintext.
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$exe = 'out/QingDrop_Windows_3.6.5.exe'
if (!(Test-Path $exe -PathType Leaf)) { throw 'Missing checked Windows installer' }
$ssl=(Get-Command openssl.exe -ErrorAction SilentlyContinue).Source
if (!$ssl) { $ssl='C:/Program Files/Git/usr/bin/openssl.exe' }
& $ssl cms -encrypt -binary -aes-256-cbc -in $exe -out sealed.cms -outform DER test-recipient.pem
if ($LASTEXITCODE -or !(Test-Path sealed.cms)) { throw 'Could not encrypt build artifact' }
Get-FileHash $exe,sealed.cms -Algorithm SHA256 | Format-List
