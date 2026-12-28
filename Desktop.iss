; QingDrop distribution overlay, 2026-12-28. Based on NekoDrop setup, GPL-2.0-only.
#define AppVersion "@VERSION@"
#ifdef Fixture
  #define Home FixtureRoot + "\QingDrop"
#else
  #define Home "{autopf}\QingDrop"
#endif

[Setup]
#ifdef Fixture
AppId=QingDropTest-{#Fixture}
PrivilegesRequired=lowest
CreateUninstallRegKey=no
#else
AppId={{21BC48AC-FFEC-4DA7-BEA3-056CEAB29C4E}
PrivilegesRequired=admin
SetupMutex=Global\QingDropDesktopInstaller
#endif
AppName=轻传 QingDrop
AppVersion={#AppVersion}
AppVerName=轻传 QingDrop {#AppVersion}
VersionInfoVersion={#AppVersion}.0
AppPublisher=QingDrop (unofficial NekoDrop UI)
AppPublisherURL=https://github.com/HakunaMatata-CN/qingdrop-releases
DefaultDirName={code:DefaultLocation}
DisableDirPage=no
UsePreviousAppDir=yes
AllowUNCPath=no
DirExistsWarning=no
DisableProgramGroupPage=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.19041
OutputBaseFilename=nekodrop-{#AppVersion}-setup
OutputDir=..\build
SolidCompression=yes
WizardStyle=modern
WizardImageFile=..\..\QingDropWizard.bmp
WizardSmallImageFile=..\..\QingDropHeader.bmp
WizardImageStretch=yes
WizardSizePercent=138,114
DisableReadyPage=no
SetupIconFile=../app/assets/nekodrop.ico
UninstallDisplayIcon={app}\nekodrop-gpui.exe
CloseApplications=no
RestartApplications=no
ShowLanguageDialog=no

@LANGUAGES@
[Messages]
zh.SetupWindowTitle=%1  ·  安装向导
zh.WizardSelectDir=安装位置
zh.SelectDirDesc=选择轻传的安装文件夹
zh.SelectDirLabel3=安装文件夹
zh.SelectDirBrowseLabel=可直接修改路径，也可以点击「浏览」选择其他位置。
zh.WizardSelectTasks=安装选项
zh.SelectTasksDesc=选择要启用的功能和快捷方式
zh.SelectTasksLabel2=文件传输和附近设备发现已包含在内。
zh.WizardReady=确认安装
zh.ReadyLabel1=请核对安装位置和选项。
zh.ReadyLabel2a=点击「安装」开始，或返回上一步调整选项。
zh.ReadyLabel2b=点击「安装」开始。
zh.WizardInstalling=正在安装轻传
zh.InstallingLabel=正在准备应用和传输组件，请稍候。
zh.FinishedHeadingLabel=轻传已安装
zh.FinishedLabel=打开轻传，即可选择附近设备或将文件拖至屏幕右下角。
zh.FinishedLabelNoIcons=你可以从安装目录打开轻传。

[Tasks]
Name: "mcp"; Description: "{cm:Mcp}"; Flags: unchecked
Name: "desktop"; Description: "{cm:Desktop}"

[Files]
#ifndef Fixture
Source: "..\..\SecureDir.ps1"; Flags: dontcopy
Source: "..\..\CloseClient.ps1"; Flags: dontcopy
Source: "..\..\CloseClient.ps1"; DestDir: "{app}"; Flags: ignoreversion
#endif
; The installed client never loads DLLs, engines or modules from the original installation.
Source: "..\build\stage\install.ps1"; Flags: dontcopy
Source: "..\build\stage\nekodrop.exe"; DestDir: "{app}"; DestName: "nekodrop-gpui.exe"; Flags: ignoreversion
Source: "..\build\stage\nekodrop-engine.exe"; DestDir: "{app}"; DestName: "qingdrop-engine.exe"; Flags: ignoreversion
Source: "..\build\stage\nekodrop-mcp.exe"; DestDir: "{app}"; Tasks: mcp; Flags: ignoreversion
Source: "..\build\stage\*"; Excludes: "\nekodrop.exe,\nekodrop-engine.exe,\nekodrop-mcp.exe,\install.ps1,\shell\*,\nekodrop-shell.dll,\tap-windows.exe,\driver\*,\radio\*,\awdl\*,\setup-tap.ps1,\restore.ps1,\restore.cmd,\uninstall.ps1"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs
; Keep a local, ACL-protected repair source even if NekoDrop currently owns the service.
; Only the guarded postinstall step or an explicit, elevated repair registers a service.
Source: "..\..\RepairService.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\build\stage\install.ps1"; DestDir: "{app}\repair"; Flags: ignoreversion
Source: "..\build\stage\tap-windows.exe"; DestDir: "{app}\repair"; Flags: ignoreversion
Source: "..\build\stage\driver\*"; DestDir: "{app}\repair\driver"; Flags: ignoreversion recursesubdirs
Source: "..\build\stage\shell\*"; DestDir: "{app}\repair\shell"; Flags: ignoreversion recursesubdirs
Source: "..\build\stage\nekodrop-engine.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\build\stage\uninstall.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\build\stage\setup-tap.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\build\stage\restore.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\build\stage\restore.cmd"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\build\stage\driver\*"; DestDir: "{app}\driver"; Flags: ignoreversion recursesubdirs
Source: "..\build\stage\radio\*"; DestDir: "{app}\radio"; Flags: ignoreversion recursesubdirs
Source: "..\build\stage\awdl\*"; DestDir: "{app}\awdl"; Flags: ignoreversion recursesubdirs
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

#ifdef Fixture
[Run]
Filename: "{cmd}"; Parameters: "/D /C exit 0"; Description: "{cm:StartNow}"; Flags: postinstall runhidden skipifsilent
#endif

[UninstallDelete]
Type: dirifempty; Name: "{app}"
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
  Primary, Failed, Syncing: Boolean;
  Steps: array[0..3] of TNewStaticText;
  Rules: array[0..2] of TBitmapImage;
  McpChoice, DesktopChoice, LaunchChoice: TNewCheckBox;

function Attributes(const Path: String): Cardinal;
  external 'GetFileAttributesW@kernel32.dll stdcall';

function DriveKind(const Path: String): Cardinal;
  external 'GetDriveTypeW@kernel32.dll stdcall';

function DefaultLocation(Param: String): String;
begin
  if not RegQueryStringValue(Hive, OwnerKey, 'Path', Result) then
    Result := ExpandConstant('{#Home}');
end;

{ Use Windows checkboxes instead of the owner-drawn checklist glyph.
  Setup's actual task and run lists retain their normal persistence and effects. }
{ Keep the installer engine, native edit, file picker, accessible tasks and
  keyboard navigation. Only the presentation of the Chinese wizard changes. }
procedure QingLayout;
var Art: TBitmapImage; Body, Margin, Width, Height, Rail, I, Span: Integer;
begin
  if ActiveLanguage <> 'zh' then Exit;
  Width := WizardForm.InnerPage.Width;
  Height := WizardForm.InnerPage.Height;
  Rail := (Height * 164) div 314;
  Margin := ScaleX(28);
  Body := Width - Rail - 2 * Margin;
  if (Body < ScaleX(365)) or (Height < ScaleY(307)) then Exit;
  WizardForm.WizardSmallBitmapImage.Visible := False;
  WizardForm.Bevel1.Visible := False;
  WizardForm.MainPanel.SetBounds(Rail, 0, Width - Rail, ScaleY(111));
  WizardForm.InnerNotebook.SetBounds(Rail + Margin, ScaleY(117), Body, Height - ScaleY(124));
  Art := TBitmapImage.Create(WizardForm);
  Art.Parent := WizardForm.InnerPage;
  Art.AutoSize := False;
  Art.Stretch := True;
  Art.Bitmap := WizardForm.WizardBitmapImage.Bitmap;
  Art.SetBounds(0, 0, Rail, Height);
  WizardForm.PageNameLabel.Font.Size := WizardForm.Font.Size + 5;
  WizardForm.PageNameLabel.SetBounds(Margin, ScaleY(51), Body, ScaleY(26));
  WizardForm.PageDescriptionLabel.SetBounds(Margin, ScaleY(81), Body, ScaleY(29));
  Span := (Body - ScaleX(56)) div 3;
  for I := 0 to 3 do begin
    Steps[I] := TNewStaticText.Create(WizardForm);
    Steps[I].Parent := WizardForm.MainPanel;
    Steps[I].AutoSize := False;
    Steps[I].Font.Color := $000000;
    Steps[I].SetBounds(Margin + Span * I, ScaleY(20), ScaleX(56), ScaleY(21));
    if I < 3 then begin
      Rules[I] := TBitmapImage.Create(WizardForm);
      Rules[I].Parent := WizardForm.MainPanel;
      Rules[I].AutoSize := False;
      Rules[I].Stretch := True;
      Rules[I].Bitmap.Width := 1;
      Rules[I].Bitmap.Height := 1;
      Rules[I].Bitmap.Canvas.Pixels[0, 0] := $E9E1D7;
      Rules[I].SetBounds(Margin + Span * I + ScaleX(58), ScaleY(28), Span - ScaleX(68), ScaleY(1));
    end;
  end;
  WizardForm.SelectDirBitmapImage.Visible := False;
  WizardForm.SelectDirLabel.Font.Style := [fsBold];
  WizardForm.SelectDirLabel.SetBounds(0, ScaleY(9), Body, ScaleY(18));
  WizardForm.DirBrowseButton.SetBounds(Body - ScaleX(80), ScaleY(33), ScaleX(80), ScaleY(25));
  WizardForm.DirEdit.SetBounds(0, ScaleY(33) + (ScaleY(25) - WizardForm.DirEdit.Height) div 2,
    Body - ScaleX(90), WizardForm.DirEdit.Height);
  WizardForm.SelectDirBrowseLabel.SetBounds(0, ScaleY(68), Body, ScaleY(34));
  WizardForm.SelectTasksLabel.SetBounds(0, ScaleY(6), Body, ScaleY(30));
  WizardForm.TasksList.SetBounds(0, ScaleY(41), Body, ScaleY(90));
end;

procedure QingSteps(Page: Integer);
var Selected, I: Integer;
begin
  if Steps[0] = nil then Exit;
  if Page = wpSelectDir then Selected := 0
  else if Page = wpSelectTasks then Selected := 1
  else if (Page = wpReady) or (Page = wpPreparing) then Selected := 2
  else Selected := 3;
  Steps[0].Caption := '①  位置';
  Steps[1].Caption := '②  选项';
  Steps[2].Caption := '③  确认';
  Steps[3].Caption := '④  完成';
  if Page = wpInstalling then Steps[3].Caption := '④  安装';
  for I := 0 to 3 do begin
    if I = Selected then Steps[I].Font.Style := [fsBold]
    else Steps[I].Font.Style := [];
    if I < 3 then begin
      if I < Selected then Rules[I].Bitmap.Canvas.Pixels[0, 0] := $E9B57D
      else Rules[I].Bitmap.Canvas.Pixels[0, 0] := $E9E1D7;
    end;
  end;
end;

#ifdef Fixture
{ Limit layout snapshots to this mock wizard's client area on the CI machine. }
function PrintWizard(Owner: HWND; DC: Integer; Options: Cardinal): Integer;
  external 'PrintWindow@user32.dll stdcall';

procedure SaveLayout(const Tag: String);
var Img: TBitmap;
begin
  Img := TBitmap.Create;
  try
    Img.Width := WizardForm.ClientWidth;
    Img.Height := WizardForm.ClientHeight;
    if PrintWizard(WizardForm.Handle, Img.Canvas.Handle, 1) <> 0 then
      Img.SaveToFile(ExpandConstant('{#FixtureRoot}\wizard-' + Tag + '.bmp'));
  finally
    Img.Free;
  end;
end;
#endif

procedure InitializeWizard;
begin
  QingLayout;
  WizardForm.Font.Color := $000000;
  WizardForm.PageNameLabel.Font.Color := $000000;
  WizardForm.PageDescriptionLabel.Font.Color := $000000;
  WizardForm.FinishedHeadingLabel.Font.Color := $000000;
  WizardForm.DirEdit.Font.Color := $000000;
end;

procedure ChoiceChanged(Sender: TObject);
begin
  if Syncing then Exit;
  if Sender = McpChoice then begin
    if McpChoice.Checked then WizardSelectTasks('mcp') else WizardSelectTasks('!mcp');
  end else if Sender = DesktopChoice then begin
    if DesktopChoice.Checked then WizardSelectTasks('desktop') else WizardSelectTasks('!desktop');
  end else if Sender = LaunchChoice then
    WizardForm.RunList.Checked[0] := LaunchChoice.Checked;
end;

function NewChoice(List: TNewCheckListBox; Row: Integer; Text: String): TNewCheckBox;
begin
  Result := TNewCheckBox.Create(WizardForm);
  Result.Parent := List.Parent;
  Result.Caption := Text;
  Result.Font.Color := $000000;
  Result.SetBounds(List.Left + ScaleX(12), List.Top + ScaleY(8 + Row * 34),
    List.Width - ScaleX(24), ScaleY(26));
  Result.TabStop := True;
  Result.OnClick := @ChoiceChanged;
end;

procedure CurPageChanged(CurPageID: Integer);
var Known: String;
begin
  if WizardSilent then Exit;
  QingSteps(CurPageID);
  if CurPageID = wpSelectDir then begin
    if RegQueryStringValue(Hive, OwnerKey, 'Path', Known) then begin
      WizardForm.DirEdit.Text := Known;
      WizardForm.DirEdit.Enabled := False;
      WizardForm.DirBrowseButton.Enabled := False;
      if ActiveLanguage = 'zh' then begin
        WizardForm.PageDescriptionLabel.Caption := '本次更新将沿用已安装的位置。';
        WizardForm.SelectDirBrowseLabel.Caption := '如需更换位置，请先卸载轻传。';
      end;
    end;
  end else if CurPageID = wpSelectTasks then begin
    Syncing := True;
    if McpChoice = nil then begin
      DesktopChoice := NewChoice(WizardForm.TasksList, 0, CustomMessage('Desktop'));
      McpChoice := NewChoice(WizardForm.TasksList, 1, CustomMessage('Mcp'));
    end;
    McpChoice.Checked := WizardIsTaskSelected('mcp');
    DesktopChoice.Checked := WizardIsTaskSelected('desktop');
    WizardForm.TasksList.Visible := False;
    Syncing := False;
  end else if (CurPageID = wpFinished) and WizardForm.RunList.Visible and
      (WizardForm.RunList.Items.Count = 1) then begin
    Syncing := True;
    LaunchChoice := NewChoice(WizardForm.RunList, 0, WizardForm.RunList.ItemCaption[0]);
    LaunchChoice.Checked := WizardForm.RunList.Checked[0];
    WizardForm.RunList.Visible := False;
    Syncing := False;
  end;
#ifdef Fixture
  if ExpandConstant('{param:QINGTEST|no}') = 'yes' then begin
    if CurPageID = wpSelectDir then SaveLayout('folder');
    if CurPageID = wpSelectTasks then SaveLayout('tasks');
    if CurPageID = wpReady then SaveLayout('ready');
    if CurPageID = wpFinished then SaveLayout('finished');
    if (CurPageID = wpSelectDir) and WizardForm.DirBrowseButton.Enabled and
        WizardForm.DirEdit.Enabled then Log('QingDrop directory page OK');
    if CurPageID = wpSelectTasks then begin
      McpChoice.Checked := True;
      DesktopChoice.Checked := False;
      if (not WizardForm.TasksList.Visible) and (McpChoice.Left >= ScaleX(8)) and
         (McpChoice.Top >= DesktopChoice.Top + DesktopChoice.Height) and
         WizardIsTaskSelected('mcp') and (not WizardIsTaskSelected('desktop')) then
        Log('QingDrop native tasks OK');
    end;
    if (CurPageID = wpFinished) and (LaunchChoice <> nil) then begin
      LaunchChoice.Checked := False;
      if (not WizardForm.RunList.Visible) and (not WizardForm.RunList.Checked[0]) then
        Log('QingDrop native finish OK');
    end;
    if (CurPageID = wpWelcome) or (CurPageID = wpSelectDir) or
       (CurPageID = wpSelectTasks) or (CurPageID = wpReady) or (CurPageID = wpFinished) then
      PostMessage(WizardForm.NextButton.Handle, $00F5, 0, 0);
  end;
#endif
end;

function IsBelowOrSame(const Child, Parent: String): Boolean;
begin
  Result := (Parent <> '') and (Pos(Lowercase(AddBackslash(Parent)), Lowercase(AddBackslash(Child))) = 1);
end;

function PlainLocalPath(Dir: String): Boolean;
var Part, Parent: String;
begin
  Result := False;
  if (Length(Dir) < 4) or (Copy(Dir, 2, 2) <> ':\') or
     (Pos('''', Dir) > 0) or (Pos('%', Dir) > 0) or
     (Pos('[', Dir) > 0) or (Pos(']', Dir) > 0) or
     (Pos('"', Dir) > 0) or (Pos(':', Copy(Dir, 3, Length(Dir))) > 0) or
     (DriveKind(Copy(Dir, 1, 3)) <> 3) then Exit;
  while Length(Dir) > 3 do begin
    Part := ExtractFileName(Dir);
    if (Part = '') or (Trim(Part) <> Part) or (Copy(Part, Length(Part), 1) = '.') then Exit;
    if DirExists(Dir) and ((Attributes(Dir) and $400) <> 0) then Exit;
    Parent := ExtractFileDir(Dir);
    if Length(Parent) >= Length(Dir) then Exit;
    Dir := Parent;
  end;
  Result := True;
end;

function IsEmptyFolder(const Dir: String): Boolean;
var Entry: TFindRec;
begin
  Result := True;
  if FindFirst(AddBackslash(Dir) + '*', Entry) then begin
    try
      repeat
        if (Entry.Name <> '.') and (Entry.Name <> '..') then begin
          Result := False;
          Exit;
        end;
      until not FindNext(Entry);
    finally
      FindClose(Entry);
    end;
  end;
end;

function DestinationError(const Dir: String): String;
var Known, HostDir: String;
begin
  Result := '请选择本机硬盘上的独立文件夹，路径请避开链接、方括号、单引号和百分号。';
  if not PlainLocalPath(Dir) then Exit;
  Result := '请单独选择轻传的安装文件夹，避开 NekoDrop 和系统目录。';
  if IsBelowOrSame(Dir, ExpandConstant('{win}')) or FileExists(Dir) then Exit;
  if RegQueryStringValue(Hive, HostKey, 'InstallLocation', HostDir) and
     (IsBelowOrSame(Dir, HostDir) or IsBelowOrSame(HostDir, Dir)) then Exit;
  if RegQueryStringValue(Hive, OwnerKey, 'Path', Known) then begin
    Result := '更新将沿用轻传的安装位置。若要更换目录，请先卸载轻传。';
    if CompareText(Dir, Known) <> 0 then Exit;
  end else if DirExists(Dir) and (not IsEmptyFolder(Dir)) then begin
    Result := '该文件夹已有其他文件。请选择新的文件夹或空文件夹。';
    Exit;
  end;
  Result := '';
end;

function NextButtonClick(CurPageID: Integer): Boolean;
var Issue: String;
begin
  Result := True;
  if (CurPageID = wpSelectDir) and (not WizardSilent) then begin
    Issue := DestinationError(RemoveBackslashUnlessRoot(WizardDirValue));
    Result := Issue = '';
    if not Result then MsgBox(Issue, mbError, MB_OK);
  end;
end;

function ServiceImage(const Dir: String): String;
begin
  Result := '"' + AddBackslash(Dir) + 'nekodrop-engine.exe" service';
end;

function ServiceIsOurs: Boolean;
var Image, Known: String;
begin
  Result := RegQueryStringValue(Hive, OwnerKey, 'Path', Known) and
    RegQueryStringValue(Hive, ServiceKey, 'ImagePath', Image) and
    (CompareText(Image, ServiceImage(Known)) = 0);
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

{ The application and NekoDrop intentionally share startup locks. The locks
  alone do not tell us which executable or session owns them. }
function TransferClientPresent: Boolean;
begin
  Result := CheckForMutexes('Local\nekodrop-ui,Global\nekodrop-ui');
end;

function WaitForTransferClient(Ticks: Integer): Boolean;
begin
  while (Ticks > 0) and TransferClientPresent do begin
    Sleep(100);
    Ticks := Ticks - 1;
  end;
  Result := not TransferClientPresent;
end;

function ClientCommand(const Mode: String): Integer;
var Code: Integer;
begin
  Result := 5;
  if Exec(PowerShellPath, '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' +
      ExpandConstant('{tmp}\CloseClient.ps1') + '" -Mode ' + Mode + ' -OwnerWindow ' + IntToStr(WizardForm.Handle),
      '', SW_HIDE, ewWaitUntilTerminated, Code) then Result := Code;
end;

function RequestClientExit: String;
var Code: Integer; RequestMode, Prompt: String;
begin
  Result := '';
  if not TransferClientPresent then Exit;
  { Quiet updater launches after requesting normal app shutdown. It should
    wait out cleanup, never infer consent to close another session. }
  if WizardSilent then begin
    if not WaitForTransferClient(160) then
      Result := '文件传输应用仍在运行。请等待退出完成后重试。';
    Exit;
  end;
  if WaitForTransferClient(6) then Exit;
  ExtractTemporaryFile('CloseClient.ps1');
  Code := ClientCommand('Probe');
  if not TransferClientPresent then Exit;
  if (Code <> 2) and (Code <> 3) then begin
    Result := 'NekoDrop、其他登录会话或无法验证的程序正在使用共享组件。请在对应账户退出应用后重试。';
    Exit;
  end;
  if Code = 3 then begin
    RequestMode := 'Legacy';
    Prompt := '当前版本的轻传正在运行。' + #13#10#13#10 +
      '旧版无法自动检查传输和未保存的设置。请先确认文件已传完、设置已保存。' + #13#10 +
      '点击「确定」将请求轻传退出并继续安装。';
  end else begin
    RequestMode := 'Request';
    Prompt := '轻传正在运行。' + #13#10#13#10 +
      '点击「确定」后，安装程序将请求轻传退出，随后继续安装。' + #13#10 +
      '如有传输任务、暂存文件或未保存的设置，安装会暂停。';
  end;
  if SuppressibleMsgBox(Prompt, mbConfirmation, MB_OKCANCEL, IDCANCEL) <> IDOK then begin
    Result := '已暂停安装，轻传保持运行。';
    Exit;
  end;
  Code := ClientCommand(RequestMode);
  if WaitForTransferClient(10) then Exit;
  if Code = 5 then
    Result := '无法确认运行中的轻传实例。未关闭其他应用，请检查后重试。'
  else
    Result := '轻传尚未退出。请先完成传输、处理暂存文件并保存设置，待后台退出后重试。';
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
var Dir, Watcher: String; Code: Integer;
begin
  Dir := RemoveBackslashUnlessRoot(ExpandConstant('{app}'));
  Result := DestinationError(Dir);
  if Result <> '' then Exit;
  Result := 'AirDrop 服务归属正在变化，请等待另一安装程序结束后重试。';
  if Primary <> Standalone then Exit;
#ifndef Fixture
  Result := RequestClientExit;
  if Result <> '' then Exit;
  if (Primary <> Standalone) or TransferClientPresent then begin
    Result := '应用或服务状态已变化，请等待退出完成后重试。';
    Exit;
  end;
  Result := '无法准备安装位置。请在本机 NTFS 或 ReFS 硬盘上选择轻传专用目录。';
  ExtractTemporaryFile('SecureDir.ps1');
  if not PlatformScript(ExpandConstant('{tmp}\SecureDir.ps1'), '') then Exit;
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
    Data := '{"modules":["quickshare","huaweishare","xiaomi","localsend","mta","mtav1","radar","dragfloat"]}';
  end else begin
    if FileExists(Marker) then DeleteFile(Marker);
    Data := '{"modules":["radar","dragfloat"]}';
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
    if not RegWriteStringValue(Hive, ServiceKey, 'ImagePath', ServiceImage(ExpandConstant('{app}'))) then RaiseException('fixture service');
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
    PlainLocalPath(Known) and
    (CompareText(Known, ExpandConstant('{app}')) = 0) and
    ((Attributes(Known) and $400) = 0);
#ifndef Fixture
  if TransferClientPresent then begin
    SuppressibleMsgBox('请先退出轻传和 NekoDrop，等待后台退出完成后再卸载。', mbError, MB_OK, IDOK);
    Result := False;
    Exit;
  end;
#endif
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
