; UTF-8 BOM. Build from the repository root through CompareCheck.ps1.
; Keep the host's engine, service, driver, settings and shell registration untouched.
#ifndef AppVersion
  #error AppVersion is required
#endif
#ifndef ClientSHA
  #error ClientSHA is required
#endif
#ifndef ClientSource
  #define ClientSource "compare-stage\nekodrop-gpui.exe"
#endif
#define CaptionText "轻传（对照测试）"
#define ClientFile "nekodrop-gpui.exe"
#ifdef CompareFixture
  #ifndef FixtureRoot
    #error FixtureRoot is required
  #endif
  #define Maintenance FixtureRoot + "\maintenance"
  #define LinkPath FixtureRoot + "\links\轻传（对照测试）"
#else
  #define Maintenance "{autopf}\QingDropCompare"
  #define LinkPath "{commonprograms}\轻传（对照测试）"
#endif

[Setup]
#ifdef CompareFixture
AppId=QingDropCompareFixture-{#CompareFixture}
PrivilegesRequired=lowest
CreateUninstallRegKey=no
OutputBaseFilename=fixture
#else
AppId={{F9841848-C30C-4CA6-B166-BC063178D913}
PrivilegesRequired=admin
CreateUninstallRegKey=yes
OutputBaseFilename=QingDrop_Compare_Windows_{#AppVersion}
#endif
AppName={#CaptionText}
AppVersion={#AppVersion}
AppPublisher=QingDrop
UninstallDisplayName={#CaptionText}
UninstallDisplayIcon={app}\QingDrop.ico
DefaultDirName={#Maintenance}
UninstallFilesDir={app}
UsePreviousAppDir=no
DisableDirPage=yes
DisableProgramGroupPage=yes
CloseApplications=no
RestartApplications=no
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.19041
OutputDir=out
SetupIconFile=QingDrop.ico
WizardStyle=modern
SolidCompression=yes

[Languages]
#ifdef ChineseMessages
Name: "zh"; MessagesFile: "{#ChineseMessages}"
#endif
Name: "en"; MessagesFile: "compiler:Default.isl"

[Files]
Source: "{#ClientSource}"; Flags: dontcopy
Source: "QingDrop.ico"; DestDir: "{app}"; Flags: onlyifdoesntexist
Source: "LICENSE"; DestDir: "{app}"; Flags: onlyifdoesntexist
Source: "GPUI.md"; DestDir: "{app}"; Flags: onlyifdoesntexist

[Registry]
#ifdef CompareFixture
Root: HKCU64; Subkey: "Software\QingDropCompareTest-{#CompareFixture}\Owner"; ValueType: string; ValueName: "Host"; ValueData: "{code:HostPath}"; Flags: uninsdeletevalue uninsdeletekeyifempty
#else
Root: HKLM64; Subkey: "Software\QingDropCompare"; ValueType: string; ValueName: "Host"; ValueData: "{code:HostPath}"; Flags: uninsdeletevalue uninsdeletekeyifempty
#endif

[Icons]
Name: "{#LinkPath}"; Filename: "{code:HostPath}\{#ClientFile}"; WorkingDir: "{code:HostPath}"; IconFilename: "{app}\QingDrop.ico"

[Code]
const
#ifdef CompareFixture
  HostKey = 'Software\QingDropCompareTest-{#CompareFixture}\Host';
  OwnerKey = 'Software\QingDropCompareTest-{#CompareFixture}\Owner';
  Hive = HKCU64;
#else
  HostKey = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{6C1F2E7A-4B8E-4E57-9C61-5E2B1D0A9F31}_is1';
  OwnerKey = 'SOFTWARE\QingDropCompare';
  Hive = HKLM64;
#endif
  ExpectedVersion = '{#AppVersion}';
  PayloadHash = '{#ClientSHA}';

var
  HostDir: String;
  CreatedClient, FinishedInstall: Boolean;

function Attributes(const Path: String): Cardinal;
  external 'GetFileAttributesW@kernel32.dll stdcall';
function CopyNew(const Source, Dest: String; FailIfExists: BOOL): BOOL;
  external 'CopyFileW@kernel32.dll stdcall';

function HostPath(Param: String): String;
begin
  Result := HostDir;
end;

function PlainPath(Path: String): Boolean;
var
  A: Cardinal;
  Parent: String;
begin
  Result := False;
  if (Length(Path) < 4) or (Copy(Path, 2, 2) <> ':\') then Exit;
  if Pos(':', Copy(Path, 3, Length(Path))) > 0 then Exit;
  if CompareText(Path, ExpandFileName(Path)) <> 0 then Exit;
  while Length(Path) > 3 do begin
    A := Attributes(Path);
    { Missing files return all bits set, which also fails this test. }
    if (A and $400) <> 0 then Exit;
    Parent := ExtractFileDir(Path);
    if Length(Parent) >= Length(Path) then Exit;
    Path := Parent;
  end;
  Result := True;
end;

function HostFolderValid(const Path: String): Boolean;
begin
  Result := False;
#ifdef CompareFixture
  if CompareText(Path, '{#FixtureRoot}\host') <> 0 then Exit;
#endif
  if not DirExists(Path) then Exit;
  Result := PlainPath(Path);
end;

function OurPayload(const Path: String): Boolean;
begin
  Result := False;
  try
    if FileExists(Path) and PlainPath(Path) then
      Result := CompareText(GetSHA256OfFile(Path), PayloadHash) = 0;
  except
    Log('Cannot verify the comparison client. Leaving it untouched.');
  end;
end;

function CheckHost(): String;
var
  Display, Publisher, VersionText, Location, ExeVersion, Target: String;
begin
  Result := '请先安装官方 NekoDrop ' + ExpectedVersion + ' 完整版。';
  if not RegQueryStringValue(Hive, HostKey, 'DisplayName', Display) then Exit;
  Result := '检测到完整轻传或无法确认的安装。对照版仅适用于官方 NekoDrop。';
  if (CompareText(Display, 'nekodrop') <> 0) and
     (CompareText(Copy(Display, 1, 9), 'nekodrop ') <> 0) then Exit;
  if (Pos('qingdrop', Lowercase(Display)) > 0) or (Pos('轻传', Display) > 0) then Exit;
  if not RegQueryStringValue(Hive, HostKey, 'Publisher', Publisher) then Exit;
  if CompareText(Publisher, 'nekodrop project') <> 0 then Exit;
  Result := '原版版本不匹配，请使用对应 NekoDrop ' + ExpectedVersion + ' 的对照版。';
  if not RegQueryStringValue(Hive, HostKey, 'DisplayVersion', VersionText) then Exit;
  if VersionText <> ExpectedVersion then Exit;
  Result := '原版安装目录或组件异常，请先修复 NekoDrop。';
  if not RegQueryStringValue(Hive, HostKey, 'InstallLocation', Location) then Exit;
  Location := RemoveBackslashUnlessRoot(Location);
  if not HostFolderValid(Location) then Exit;
  if not PlainPath(Location + '\nekodrop.exe') then Exit;
  if not PlainPath(Location + '\nekodrop-engine.exe') then Exit;
  if not FileExists(Location + '\nekodrop-engine.exe') then Exit;
  if not FileExists(Location + '\modules.json') then Exit;
  if not GetVersionNumbersString(Location + '\nekodrop.exe', ExeVersion) then Exit;
  Result := '原版程序文件版本不匹配，需要 NekoDrop ' + ExpectedVersion + '。';
  if ExeVersion <> ExpectedVersion + '.0' then Exit;
  Result := '对照版已安装，或已有同名目录、文件或快捷方式。为保护已有内容，已停止安装。';
  Target := Location + '\{#ClientFile}';
  if FileExists(Target) or DirExists(Target) then Exit;
  if RegKeyExists(Hive, OwnerKey) then Exit;
  if DirExists(ExpandConstant('{#Maintenance}')) or FileExists(ExpandConstant('{#Maintenance}')) then Exit;
  if FileExists(ExpandConstant('{#LinkPath}.lnk')) then Exit;
  HostDir := Location;
  Result := '';
end;

function InitializeSetup(): Boolean;
var
  Problem: String;
begin
  Problem := CheckHost();
  Result := Problem = '';
  if not Result then begin
#ifdef CompareFixture
    SaveStringToFile('{#FixtureRoot}\rejected.txt', 'CompareHostRejected', False);
#endif
    SuppressibleMsgBox(Problem, mbError, MB_OK, IDOK);
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := CheckHost();
  if Result <> '' then Exit;
  if CompareText(ExpandConstant('{app}'), ExpandConstant('{#Maintenance}')) <> 0 then
    Result := '对照版维护目录不能更改。';
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  Source, Target: String;
begin
  if CurStep = ssInstall then begin
    ExtractTemporaryFile('{#ClientFile}');
    Source := ExpandConstant('{tmp}\{#ClientFile}');
    Target := HostDir + '\{#ClientFile}';
    if not OurPayload(Source) then RaiseException('对照版文件校验失败。');
    if not HostFolderValid(HostDir) then RaiseException('原版目录已变化。');
    { FailIfExists is enforced by Windows, including a race after preflight. }
    if not CopyNew(Source, Target, True) then RaiseException('无法安全创建对照版文件，安装已停止。');
    CreatedClient := True;
    if not OurPayload(Target) then RaiseException('对照版安装校验失败。');
  end;
  if CurStep = ssPostInstall then FinishedInstall := True;
end;

procedure RemoveOwnedClient(const Location: String);
var
  Target: String;
begin
  if not HostFolderValid(Location) then Exit;
  Target := Location + '\{#ClientFile}';
  if not FileExists(Target) then Exit;
  if not OurPayload(Target) then begin
    Log('The file no longer matches this comparison build. Preserving it.');
    Exit;
  end;
  if not DeleteFile(Target) then begin
    Log('Could not remove the comparison client.');
    SuppressibleMsgBox('轻传程序文件仍被占用。请退出程序后检查以下文件，保留原版的 nekodrop.exe：' + #13#10 + Target, mbError, MB_OK, IDOK);
  end;
end;

procedure DeinitializeSetup();
begin
  if CreatedClient and not FinishedInstall then RemoveOwnedClient(HostDir);
end;

function InitializeUninstall(): Boolean;
var
  Location, Target: String;
begin
  Result := True;
  if RegQueryStringValue(Hive, OwnerKey, 'Host', Location) then begin
    Target := Location + '\{#ClientFile}';
    if HostFolderValid(Location) and OurPayload(Target) then
      if (Attributes(Target) and 1) <> 0 then begin
        SuppressibleMsgBox('轻传程序文件为只读，请解除只读后重试。', mbError, MB_OK, IDOK);
        Result := False;
        Exit;
      end;
  end;
#ifndef CompareFixture
  Result := not CheckForMutexes('Global\nekodrop-ui,Local\nekodrop-ui');
  if not Result then
    SuppressibleMsgBox('请先从托盘退出轻传或 NekoDrop，再卸载对照版。', mbError, MB_OK, IDOK);
#endif
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Location: String;
begin
  if CurUninstallStep = usUninstall then
    if RegQueryStringValue(Hive, OwnerKey, 'Host', Location) then
      RemoveOwnedClient(Location);
end;
