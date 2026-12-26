# Run from pwsh on a Windows Actions runner with OpenSSL on PATH.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$work = Join-Path $PSScriptRoot ('unlock-test-' + [Guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $work

function Invoke-OpenSslTest {
    & openssl @args
    if ($LASTEXITCODE -ne 0) { throw 'OpenSSL fixture creation failed.' }
}

function New-TestKey([string]$Name) {
    Invoke-OpenSslTest req -newkey rsa:2048 -nodes -x509 -days 1 -subj "/CN=$Name" -keyout "$Name.key" -out "$Name.pem"
    Invoke-OpenSslTest pkcs12 -export -inkey "$Name.key" -in "$Name.pem" -out "$Name.pfx" -passout 'pass:' -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1
}

function Confirm-Unlock([string]$File, [bool]$Success) {
    $result = & $shell -NoLogo -NoProfile -NonInteractive -File ./Unlock.ps1 -Path $File 2>&1
    $code = $LASTEXITCODE
    if (($code -eq 0) -ne $Success) { throw "Unexpected $shell exit $code on $File. $result" }
    if ($Success) {
        if ((Get-FileHash -LiteralPath $name -Algorithm SHA256).Hash -ne $expected) {
            throw 'Decrypted data differs from the original.'
        }
    } elseif (Test-Path -LiteralPath $name) {
        if ((Get-FileHash -LiteralPath $name -Algorithm SHA256).Hash -ne $sentinel) {
            throw 'A failed operation wrote or overwrote its output.'
        }
    }
}

try {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Unlock.ps1') -Destination $work
    Push-Location -LiteralPath $work
    try {
        New-TestKey 'fixture'
        New-TestKey 'unrelated'
        Set-Content -LiteralPath 'fixture.txt' -Value 'Temporary QingDrop test fixture.'
        Compress-Archive -LiteralPath 'fixture.txt' -DestinationPath 'original.zip'
        $expected = (Get-FileHash -LiteralPath 'original.zip' -Algorithm SHA256).Hash
        $shells = @('pwsh')
        if ($IsWindows -or $PSVersionTable.PSEdition -eq 'Desktop') { $shells += 'powershell.exe' }
        foreach ($shell in $shells) {
            foreach ($variant in @('Windows', 'Compare_Windows')) {
                $name = "QingDrop_$($variant)_1.2.3.zip"
                $cms = "$name.cms"
                $manifest = "$name.sha256"
                $sentinel = ''
                Invoke-OpenSslTest cms -encrypt -binary -aes-256-cbc -in 'original.zip' -out $cms -outform DER 'fixture.pem'
                "$expected  $name" | Set-Content -LiteralPath $manifest -Encoding Ascii
                Compress-Archive -LiteralPath @($cms, $manifest) -DestinationPath 'download.zip' -Force
                Copy-Item -LiteralPath 'fixture.pfx' -Destination 'QingDrop-Test.pfx' -Force
                Confirm-Unlock 'download.zip' $true
                Remove-Item -LiteralPath $name
                Confirm-Unlock $cms $true
                Set-Content -LiteralPath $name -Value 'Do not overwrite.'
                $sentinel = (Get-FileHash -LiteralPath $name -Algorithm SHA256).Hash
                Confirm-Unlock 'download.zip' $false
                if (-not (Test-Path -LiteralPath $name)) { throw 'Existing file removed.' }
                Remove-Item -LiteralPath $name
                $sentinel = ''
                (('0' * 64) + "  $name") | Set-Content -LiteralPath $manifest -Encoding Ascii
                Confirm-Unlock $cms $false
                Copy-Item -LiteralPath 'unrelated.pfx' -Destination 'QingDrop-Test.pfx' -Force
                Confirm-Unlock 'download.zip' $false
                Remove-Item -LiteralPath 'QingDrop-Test.pfx'
                Confirm-Unlock 'download.zip' $false
                # Finally verify recovery after replacing the missing key. A negative
                # test must not supply the exit code of the Actions pwsh wrapper.
                Copy-Item -LiteralPath 'fixture.pfx' -Destination 'QingDrop-Test.pfx'
                Confirm-Unlock 'download.zip' $true
                Remove-Item -LiteralPath $name
                Write-Host "$shell / $variant passed."
            }
        }
    } finally { Pop-Location }
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force
}
