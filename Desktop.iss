; QingDrop distribution overlay, 2026-12-27. Based on NekoDrop setup, GPL-2.0-only.
#define AppVersion "@VERSION@"
#ifdef Fixture
  #define Home FixtureRoot + "\QingDropDesktop"
#else
  #define Home "{autopf}\QingDropDesktop"
#endif

[Setup]
#ifdef Fixture
AppId=QingDropTest-{#Fixture}
PrivilegesRequired=lowest
CreateUninstallRegKey=no
#else
AppId={{21BC48AC-FFEC-4DA7-BEA3-056CEAB29C4E}
PrivilegesRequired=admin
AppMutex=Local\nekodrop-ui,Global\nekodrop-ui
SetupMutex=Global\QingDropDesktopInstaller
#endif
AppName=轻传 QingDrop
AppVersion={#AppVersion}
VersionInfoVersion={#AppVersion}.0
AppPublisher=QingDrop (unofficial NekoDrop UI)
AppPublisherURL=https://github.com/HakunaMatata-CN/qingdrop-releases
DefaultDirName={#Home}
DisableDirPage=yes
UsePreviousAppDir=no
DisableProgramGroupPage=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.19041
OutputBaseFilename=nekodrop-{#AppVersion}-setup
OutputDir=..\build
SolidCompression=yes
WizardStyle=modern
SetupIconFile=../app/assets/nekodrop.ico
UninstallDisplayIcon={app}\nekodrop-gpui.exe
CloseApplications=no
RestartApplications=no
ShowLanguageDialog=no

@LANGUAGES@
[Tasks]
Name: "mcp"; Description: "{cm:Mcp}"; Flags: unchecked
Name: "desktop"; Description: "{cm:Desktop}"

[Files]
; The installed client never loads DLLs, engines or modules from the original installation.
Source: "..\build\stage\install.ps1"; Flags: dontcopy
Source: "..\build\stage\nekodrop.exe"; DestDir: "{app}"; DestName: "nekodrop-gpui.exe"; Flags: ignoreversion
Source: "..\build\stage\nekodrop-engine.exe"; DestDir: "{app}"; DestName: "qingdrop-engine.exe"; Flags: ignoreversion
Source: "..\build\stage\nekodrop-mcp.exe"; DestDir: "{app}"; Tasks: mcp; Flags: ignoreversion
Source: "..\build\stage\*"; Excludes: "\nekodrop.exe,\nekodrop-engine.exe,\nekodrop-mcp.exe,\install.ps1,\shell\*,\nekodrop-shell.dll,\tap-windows.exe,\driver\*,\radio\*,\awdl\*,\setup-tap.ps1,\restore.ps1,\restore.cmd,\uninstall.ps1"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs
; The machine-wide components are installed only when the original has not claimed them.
Source: "..\build\stage\nekodrop-engine.exe"; DestDir: "{app}"; Flags: ignoreversion; Check: OwnPlatform
Source: "..\build\stage\uninstall.ps1"; DestDir: "{app}"; Flags: ignoreversion; Check: OwnPlatform
Source: "..\build\stage\setup-tap.ps1"; DestDir: "{app}"; Flags: ignoreversion; Check: OwnPlatform
Source: "..\build\stage\restore.ps1"; DestDir: "{app}"; Flags: ignoreversion; Check: OwnPlatform
Source: "..\build\stage\restore.cmd"; DestDir: "{app}"; Flags: ignoreversion; Check: OwnPlatform
Source: "..\build\stage\driver\*"; DestDir: "{app}\driver"; Flags: ignoreversion recursesubdirs; Check: OwnPlatform
Source: "..\build\stage\radio\*"; DestDir: "{app}\radio"; Flags: ignoreversion recursesubdirs; Check: OwnPlatform
Source: "..\build\stage\awdl\*"; DestDir: "{app}\awdl"; Flags: ignoreversion recursesubdirs; Check: OwnPlatform
#ifndef Fixture
Source: "..\build\stage\*"; DestDir: "{tmp}\nekodrop-stage"; Flags: recursesubdirs ignoreversion deleteafterinstall; Check: OwnPlatform
#endif

[Registry]
#ifdef Fixture
Root: HKCU64; Subkey: "Software\QingDropTest-{#Fixture}\Owner"; ValueType: string; ValueName: "Path"; ValueData: "{app}"; Flags: uninsdeletevalue uninsdeletekeyifempty
#else
Root: HKLM64; Subkey: "Software\QingDropDesktop"; ValueType: string; ValueName: "Path"; ValueData: "{app}"; Flags: uninsdeletevalue uninsdeletekeyifempty

[Icons]
Name: "{autoprograms}\轻传\轻传"; Filename: "{app}\nekodrop-gpui.exe"; AppUserModelID: "QingDrop.app"
Name: "{autodesktop}\轻传"; Filename: "{app}\nekodrop-gpui.exe"; AppUserModelID: "QingDrop.app"; Tasks: desktop
Name: "{autoprograms}\轻传\轻传 - 诊断报告"; Filename: "{app}\report.cmd"; IconFilename: "{sys}\imageres.dll"; IconIndex: 76
Name: "{autoprograms}\轻传\轻传 - 恢复 Windows Wi-Fi"; Filename: "{app}\restore.cmd"; IconFilename: "{sys}\netshell.dll"; IconIndex: 0; Check: OwnPlatform

[Run]
Filename: "{app}\nekodrop-gpui.exe"; Parameters: "{code:ClientArgs}"; Description: "{cm:StartNow}"; Flags: postinstall nowait skipifsilent runasoriginaluser; Check: CanStart

[UninstallRun]
Filename: "{app}\nekodrop-flclash-link.exe"; Parameters: "--disable"; Flags: waituntilterminated skipifdoesntexist runhidden; RunOnceId: "qingdrop-clash"
Filename: "{app}\nekodrop-gpui.exe"; Parameters: "--unregister"; Flags: waituntilterminated skipifdoesntexist runhidden; RunOnceId: "qingdrop-unregister"
#endif

[UninstallDelete]
Type: files; Name: "{app}\modules.json"
Type: files; Name: "{app}\lan-share-only"
Type: files; Name: "{app}\driver\nekodrop-signing.cer"
Type: files; Name: "{app}\radio\firmware\*.ucode"
Type: files; Name: "{app}\radio\firmware\*.pnvm"
Type: files; Name: "{app}\radio\firmware\*.bin"
Type: dirifempty; Name: "{app}\radio\firmware"
Type: dirifempty; Name: "{app}\radio"
Type: dirifempty; Name: "{app}\driver"
#ifndef Fixture
Type: files; Name: "{commonappdata}\QingDropDesktop\install.log"
Type: files; Name: "{commonappdata}\QingDropDesktop\install-error.txt"
Type: files; Name: "{commonappdata}\QingDropDesktop\uninstall.log"
Type: files; Name: "{commonappdata}\QingDropDesktop\lan-share-restore-auto"
Type: dirifempty; Name: "{commonappdata}\QingDropDesktop"
#endif

[Code]
const
#ifdef Fixture
  Hive = HKCU64;
  HostKey = 'Software\QingDropTest-{#Fixture}\Host';
  ServiceKey = 'Software\QingDropTest-{#Fixture}\Service';
  OwnerKey = 'Software\QingDropTest-{#Fixture}\Owner';
  CompareKey = 'Software\QingDropTest-{#Fixture}\Compare';
#else
  Hive = HKLM64;
  HostKey = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{6C1F2E7A-4B8E-4E57-9C61-5E2B1D0A9F31}_is1';
  ServiceKey = 'SYSTEM\CurrentControlSet\Services\NekoDropService';
  OwnerKey = 'SOFTWARE\QingDropDesktop';
  CompareKey = 'SOFTWARE\QingDropCompare';
#endif
var
  Primary, Failed: Boolean;

function Attributes(const Path: String): Cardinal;
  external 'GetFileAttributesW@kernel32.dll stdcall';

function ServiceImage: String;
begin
  Result := '"' + ExpandConstant('{#Home}\nekodrop-engine.exe') + '" service';
end;

function ServiceIsOurs: Boolean;
var Image: String;
begin
  Result := RegQueryStringValue(Hive, ServiceKey, 'ImagePath', Image) and
    (CompareText(Image, ServiceImage) = 0);
end;

function OwnPlatform: Boolean;
begin
  Result := Primary;
end;

function Standalone: Boolean;
begin
  Result := not RegKeyExists(Hive, HostKey) and
    (not RegKeyExists(Hive, ServiceKey) or ServiceIsOurs);
end;

function InitializeSetup(): Boolean;
var Title: String;
begin
  Result := False;
  if RegKeyExists(Hive, CompareKey) then begin
    SuppressibleMsgBox('请先卸载旧的「轻传（对照测试）」，保留 NekoDrop。', mbError, MB_OK, IDOK);
    Exit;
  end;
  if RegQueryStringValue(Hive, HostKey, 'DisplayName', Title) and
     (Pos('qingdrop', Lowercase(Title)) > 0) then begin
    SuppressibleMsgBox('检测到使用旧安装标识的轻传。请备份后卸载旧轻传，再安装独立版。', mbError, MB_OK, IDOK);
    Exit;
  end;
  Primary := Standalone;
  Result := True;
end;

#ifndef Fixture
function PowerShellPath: String;
begin
  Result := ExpandConstant('{win}\sysnative\WindowsPowerShell\v1.0\powershell.exe');
  if not FileExists(Result) then Result := ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe');
end;

function PlatformScript(const Script, Options: String): Boolean;
var Code: Integer;
begin
  Result := Exec(PowerShellPath, '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' +
    Script + '" -Target "' + ExpandConstant('{app}') + '" ' + Options,
    '', SW_HIDE, ewWaitUntilTerminated, Code) and (Code = 0);
end;
#endif

function PrepareToInstall(var NeedsRestart: Boolean): String;
var Dir, Known, HostDir, Watcher: String; Code: Integer;
begin
  Result := '轻传安装目录与现有程序冲突。请保留原版目录，使用默认安装路径。';
  Dir := ExpandConstant('{app}');
  if CompareText(Dir, ExpandConstant('{#Home}')) <> 0 then Exit;
  if RegQueryStringValue(Hive, HostKey, 'InstallLocation', HostDir) and
     (CompareText(RemoveBackslashUnlessRoot(HostDir), Dir) = 0) then Exit;
  if DirExists(Dir) then begin
    if (Attributes(Dir) and $400) <> 0 then Exit;
    if not RegQueryStringValue(Hive, OwnerKey, 'Path', Known) or
       (CompareText(Known, Dir) <> 0) then Exit;
  end;
  Result := 'AirDrop 服务归属正在变化，请等待另一安装程序结束后重试。';
  if Primary <> Standalone then Exit;
#ifndef Fixture
  Watcher := Dir + '\nekodrop-flclash-link.exe';
  if FileExists(Watcher) then
    ExecAsOriginalUser(Watcher, '--stop', Dir, SW_HIDE, ewWaitUntilTerminated, Code);
  if Primary and ServiceIsOurs then begin
    ExtractTemporaryFile('install.ps1');
    Result := '轻传无法安全停止自己的 AirDrop 服务，安装已暂停。';
    if not PlatformScript(ExpandConstant('{tmp}\install.ps1'), '-PrepareUpgrade') then Exit;
  end;
#endif
  Result := '';
end;

procedure SetSharedDefaults;
var HostDir, Marker, Modules: String; Lan: Boolean; Data: AnsiString;
begin
  Marker := ExpandConstant('{app}\lan-share-only');
  Modules := ExpandConstant('{app}\modules.json');
  Lan := not RegKeyExists(Hive, ServiceKey);
  if RegQueryStringValue(Hive, HostKey, 'InstallLocation', HostDir) then
    if FileExists(AddBackslash(HostDir) + 'lan-share-only') then Lan := True;
  if Lan then begin
    SaveStringToFile(Marker, 'Windows networking; AirDrop radio disabled.', False);
    Data := '{"modules":["quickshare","huaweishare","xiaomi","localsend","mta","mtav1","radar"]}';
  end else begin
    if FileExists(Marker) then DeleteFile(Marker);
    Data := '{"modules":["radar"]}';
  end;
  if not FileExists(Modules) then
    if not SaveStringToFile(Modules, Data, False) then RaiseException('无法保存轻传模块配置。');
end;

function CanStart: Boolean;
begin
  Result := not Failed;
end;

function ClientArgs(Param: String): String;
begin
  Result := '';
  if FileExists(ExpandConstant('{app}\lan-share-only')) then Result := '--settings';
end;

function GetCustomSetupExitCode: Integer;
begin
  if Failed then Result := 1 else Result := 0;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var Args, Watcher: String; Data: AnsiString; I, Code: Integer;
begin
  if CurStep <> ssPostInstall then Exit;
  if Primary then begin
#ifdef Fixture
    if not RegWriteStringValue(Hive, ServiceKey, 'ImagePath', ServiceImage) then RaiseException('fixture service');
    SetSharedDefaults;
#else
    WizardForm.StatusLabel.Caption := CustomMessage('Installing');
    WizardForm.ProgressGauge.Style := npbstMarquee;
    try
      Failed := not PlatformScript(ExpandConstant('{tmp}\nekodrop-stage\install.ps1'), '-Modules auto');
    finally
      WizardForm.ProgressGauge.Style := npbstNormal;
    end;
    if Failed then begin
      SuppressibleMsgBox('轻传的 AirDrop 系统组件安装未完成。请查看 ' +
        ExpandConstant('{commonappdata}\QingDropDesktop\install.log'), mbError, MB_OK, IDOK);
      Exit;
    end;
#endif
  end else SetSharedDefaults;
#ifndef Fixture
  Watcher := ExpandConstant('{app}\nekodrop-flclash-link.exe');
  if FileExists(Watcher) and LoadStringFromFile(ExpandConstant('{app}\modules.json'), Data) then
    if Pos('"clash"', String(Data)) > 0 then
      ExecAsOriginalUser(Watcher, '--enable', ExpandConstant('{app}'), SW_HIDE, ewNoWait, Code);
  if WizardSilent then begin
    Args := '--background';
    for I := 1 to ParamCount do
      if CompareText(ParamStr(I), '/SHOWAPP') = 0 then Args := ClientArgs('');
    ExecAsOriginalUser(ExpandConstant('{app}\nekodrop-gpui.exe'), Args,
      ExpandConstant('{app}'), SW_SHOWNORMAL, ewNoWait, Code);
  end;
#endif
end;

function InitializeUninstall(): Boolean;
var Known: String;
begin
  Result := RegQueryStringValue(Hive, OwnerKey, 'Path', Known) and
    (CompareText(Known, ExpandConstant('{#Home}')) = 0) and
    (CompareText(Known, ExpandConstant('{app}')) = 0) and
    ((Attributes(Known) and $400) = 0);
  if ServiceIsOurs and RegKeyExists(Hive, HostKey) then Result := False;
  if not Result then
    SuppressibleMsgBox('无法安全确认轻传目录或服务的归属。请先修复当前安装。', mbError, MB_OK, IDOK);
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var Code: Integer;
begin
  if CurUninstallStep <> usUninstall then Exit;
  if ServiceIsOurs then begin
    if not Standalone then Abort;
#ifdef Fixture
    if not RegDeleteKeyIncludingSubkeys(Hive, ServiceKey) then Abort;
#else
    if not PlatformScript(ExpandConstant('{app}\uninstall.ps1'), '-Inno') then begin
      SuppressibleMsgBox('AirDrop 服务未能安全移除，已停止卸载。', mbError, MB_OK, IDOK);
      Abort;
    end;
#endif
  end;
#ifndef Fixture
  Exec(PowerShellPath, '-NoProfile -NonInteractive -Command "Get-NetFirewallRule -Group ''QingDrop Desktop'' -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction Stop"',
    '', SW_HIDE, ewWaitUntilTerminated, Code);
#endif
end;
