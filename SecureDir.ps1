#requires -Version 5.1
# QingDrop, 2026-12-27. Prepare the private application folder before any copies.
[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Target, [switch]$Probe)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if (![Environment]::Is64BitProcess) { throw '64-bit PowerShell required' }
$full = [IO.Path]::GetFullPath($Target)
if ($full -ine $Target -or $full -notmatch '^[A-Za-z]:\\[^\\]' -or $full.Substring(2) -match "['%:\[\]]" ) {
    throw 'Invalid installation path'
}
$drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($full))
if ($drive.DriveType -ne [IO.DriveType]::Fixed -or $drive.DriveFormat -notin 'NTFS','ReFS') {
    throw 'A local fixed disk with Windows access control is required'
}
function Test-Parents {
    for ($p = [IO.DirectoryInfo]::new($full); $null -ne $p; $p = $p.Parent) {
        if ($p.Exists -and ($p.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Linked folder' }
    }
}
Test-Parents
$owner = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\QingDropDesktop')
$known = $null
if ($owner) {
    try { $known = $owner.GetValue('Path',$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) }
    finally { $owner.Close() }
}
if ($Probe) {
    if (!$full.StartsWith([IO.Path]::GetTempPath(), [StringComparison]::OrdinalIgnoreCase) -or
        [IO.Directory]::Exists($full)) { throw 'Use an unused temporary folder' }
    $known = $null
} elseif ($known -and $known -ine $full) { throw 'Upgrade path does not match the registered path' }
if ([IO.Directory]::Exists($full) -and !$known -and [IO.Directory]::GetFileSystemEntries($full).Length) {
    throw 'A new installation requires a dedicated folder'
}
# The local service and the application must never load user-writable binaries.
$acl = [Security.AccessControl.DirectorySecurity]::new()
$acl.SetSecurityDescriptorSddlForm('O:BAD:P(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)(A;OICI;0x1200a9;;;BU)(A;OICI;0x1200a9;;;AC)(A;OICI;0x1200a9;;;S-1-15-2-2)')
if (![IO.Directory]::Exists($full)) {
    [void][IO.Directory]::CreateDirectory($full,$acl)
}
Test-Parents
if (!$known -and [IO.Directory]::GetFileSystemEntries($full).Length) { throw 'Directory is no longer empty' }
[IO.Directory]::SetAccessControl($full,$acl)
if (![IO.Directory]::GetAccessControl($full).AreAccessRulesProtected) { throw 'Directory security failed' }
Test-Parents
