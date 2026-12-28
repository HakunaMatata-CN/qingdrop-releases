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
[LangOptions]
; Let Setup measure the Chinese dialog font before scaling any native controls.
zh.DialogFontName=Microsoft YaHei UI
zh.DialogFontSize=9
zh.DialogFontBaseScaleHeight=16
zh.WelcomeFontName=Microsoft YaHei UI
zh.WelcomeFontSize=14

[Messages]
zh.SetupWindowTitle=%1  ·  安装向导
zh.WizardSelectDir=安装位置
zh.SelectDirDesc=选择轻传的安装文件夹。
zh.SelectDirLabel3=安装文件夹
zh.SelectDirBrowseLabel=可直接修改路径，也可以点击「浏览」选择其他位置。
zh.WizardSelectTasks=安装选项
zh.SelectTasksDesc=选择需要的快捷方式和可选功能。
zh.SelectTasksLabel2=文件传输和附近设备发现已包含在内。
zh.WizardReady=确认安装
zh.ReadyLabel1=请核对安装位置和选项。
zh.ReadyLabel2a=点击「安装」开始，或返回上一步调整选项。
zh.ReadyLabel2b=点击「安装」开始。
zh.ReadyMemoDir=安装位置
zh.ReadyMemoTasks=安装选项
zh.WizardPreparing=准备安装
zh.PreparingDesc=正在检查安装环境和轻传的运行状态。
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
Source: "..\build\stage\driver\*"; DestDir: "{app}\driver"; Flags: onlyifdoesntexist recursesubdirs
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
  Primary, Failed, Syncing, RepairIncomplete, ManualLaunch: Boolean;
  ServiceStage: String;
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
var
  Art: TBitmapImage;
  Measure: TBitmap;
  Body, Margin, Width, Height, Rail, I, Span, Gap, StepWidth, CenterY: Integer;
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
  { Reserve a full line of white space between the progress row and page title.
    On shorter screens keep room for the native confirmation and error pages. }
  Gap := ScaleY(17);
  if Height < ScaleY(335) then Gap := ScaleY(10);
  WizardForm.MainPanel.SetBounds(Rail, 0, Width - Rail, ScaleY(115) + Gap);
  WizardForm.InnerNotebook.SetBounds(Rail + Margin, ScaleY(120) + Gap, Body, Height - ScaleY(127) - Gap);
  Art := TBitmapImage.Create(WizardForm);
  Art.Parent := WizardForm.InnerPage;
  Art.AutoSize := False;
  Art.Stretch := True;
  Art.Bitmap := WizardForm.WizardBitmapImage.Bitmap;
  Art.SetBounds(0, 0, Rail, Height);
  WizardForm.PageNameLabel.Font.Name := WizardForm.Font.Name;
  WizardForm.PageNameLabel.Font.Size := WizardForm.Font.Size + 5;
  WizardForm.PageNameLabel.Font.Style := [fsBold];
  WizardForm.PageNameLabel.SetBounds(Margin, ScaleY(51) + Gap, Body, ScaleY(29));
  WizardForm.PageDescriptionLabel.Font.Style := [];
  WizardForm.PageDescriptionLabel.SetBounds(Margin, ScaleY(84) + Gap, Body, ScaleY(30));
  { Measure once at the heavier weight to keep each step stationary. }
  Measure := TBitmap.Create;
  try
    Measure.Width := 1;
    Measure.Height := 1;
    Measure.Canvas.Font.Assign(WizardForm.Font);
    Measure.Canvas.Font.Style := [fsBold];
    StepWidth := Measure.Canvas.TextWidth('04  完成') + ScaleX(4);
    CenterY := ScaleY(22) + Measure.Canvas.TextHeight('04  完成') div 2;
  finally
    Measure.Free;
  end;
  if StepWidth < ScaleX(48) then StepWidth := ScaleX(48);
  if StepWidth > (Body - 3 * ScaleX(26)) div 4 then
    StepWidth := (Body - 3 * ScaleX(26)) div 4;
  Span := (Body - StepWidth) div 3;
  for I := 0 to 3 do begin
    Steps[I] := TNewStaticText.Create(WizardForm);
    Steps[I].Parent := WizardForm.MainPanel;
    Steps[I].AutoSize := False;
    Steps[I].Font.Color := $000000;
    Steps[I].Alignment := taCenter;
    if I = 0 then Steps[I].Alignment := taLeftJustify;
    if I = 3 then Steps[I].Alignment := taRightJustify;
    Steps[I].SetBounds(Margin + Span * I, ScaleY(22), StepWidth, ScaleY(22));
    if I < 3 then begin
      Rules[I] := TBitmapImage.Create(WizardForm);
      Rules[I].Parent := WizardForm.MainPanel;
      Rules[I].AutoSize := False;
      Rules[I].Stretch := True;
      Rules[I].Bitmap.Width := 1;
      Rules[I].Bitmap.Height := 1;
      Rules[I].Bitmap.Canvas.Pixels[0, 0] := $E9E1D7;
      Rules[I].SetBounds(Margin + Span * I + StepWidth + ScaleX(9), CenterY,
        Span - StepWidth - ScaleX(18), ScaleY(1));
    end;
  end;
  { Preserve native button widths, focus behavior and keyboard accelerators. }
  Gap := ScaleX(9);
  WizardForm.NextButton.Left := WizardForm.CancelButton.Left - Gap - WizardForm.NextButton.Width;
  WizardForm.BackButton.Left := WizardForm.NextButton.Left - Gap - WizardForm.BackButton.Width;
  WizardForm.SelectDirBitmapImage.Visible := False;
  WizardForm.SelectDirLabel.Font.Style := [fsBold];
  WizardForm.SelectDirLabel.SetBounds(0, ScaleY(9), Body, ScaleY(18));
  WizardForm.DirBrowseButton.SetBounds(Body - ScaleX(80), ScaleY(36), ScaleX(80), ScaleY(26));
  WizardForm.DirEdit.SetBounds(0, ScaleY(36) + (ScaleY(26) - WizardForm.DirEdit.Height) div 2,
    Body - ScaleX(90), WizardForm.DirEdit.Height);
  WizardForm.SelectDirBrowseLabel.SetBounds(0, ScaleY(74), Body, ScaleY(38));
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
  Steps[0].Caption := '01  位置';
  Steps[1].Caption := '02  选项';
  Steps[2].Caption := '03  确认';
  Steps[3].Caption := '04  完成';
  if Page = wpInstalling then Steps[3].Caption := '04  安装';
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
    WizardForm.Repaint;
    { Render only the wizard itself. Ask child controls to paint to the
      bitmap too, including controls behind a non-interactive desktop. }
    PrintWizard(WizardForm.Handle, Img.Canvas.Handle, 3);
    SendMessage(WizardForm.Handle, $0317, Img.Canvas.Handle, $001C);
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
  if (CurPageID = wpFinished) and (Failed or RepairIncomplete or ManualLaunch) then begin
    if Failed then begin
      WizardForm.FinishedHeadingLabel.Caption := '安装未完成';
      WizardForm.FinishedLabel.Caption := '请按刚才的提示处理后重新运行安装程序。';
    end else if RepairIncomplete then begin
      WizardForm.FinishedHeadingLabel.Caption := 'AirDrop 暂不可用';
      WizardForm.FinishedLabel.Caption := '轻传已安装。请从开始菜单打开轻传，在「Wi-Fi」中检查服务。';
    end else begin
      WizardForm.FinishedLabel.Caption := '请从开始菜单打开轻传，以便从资源管理器拖入文件。';
    end;
  end;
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
#ifdef Fixture
  if ExpandConstant('{param:QINGTEST|no}') = 'yes' then begin
    if CurPageID = wpSelectDir then SaveLayout('folder');
    if CurPageID = wpSelectTasks then SaveLayout('tasks');
    if CurPageID = wpReady then SaveLayout('ready');
    if CurPageID = wpFinished then SaveLayout('finished');
    if (CurPageID = wpSelectDir) and (Steps[0] <> nil) then begin
      if (WizardForm.PageNameLabel.Top - Steps[0].Top - Steps[0].Height >= ScaleY(15)) and
          (WizardForm.SelectDirBrowseLabel.Top >= WizardForm.DirBrowseButton.Top + WizardForm.DirBrowseButton.Height + ScaleY(10)) then
        Log('QingDrop heading and step spacing OK');
      Log('QingDrop font ' + WizardForm.Font.Name + ' / ' + IntToStr(WizardForm.Font.Size));
    end;
  end;
#endif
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

function CloseReason(Code: Integer): String;
begin
  case Code of
    0: Result := '其他会话或 NekoDrop 正在使用传输组件。请退出后重试。';
    4: Result := '轻传尚未退出。请完成传输、处理暂存文件并保存设置后重试。';
    5: Result := '无法核实轻传进程的安装路径或登录身份。请用启动轻传的账户重试。';
    6: Result := '未能送达退出请求。请在托盘中退出轻传，再重试。';
    7: Result := 'Windows 未能关闭轻传。请检查轻传窗口是否有待确认的操作。';
    8: Result := '发现多个轻传进程。请等待启动或退出完成，再重试。';
    9: Result := '轻传的运行状态已改变。请重新确认后继续。';
    11: Result := '已取消关闭，轻传仍在运行。';
  else
    Result := '无法完成退出请求。请稍后重试。';
  end;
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
  Log('QingDrop close probe: ' + IntToStr(Code));
  if not TransferClientPresent then Exit;
  if (Code <> 2) and (Code <> 3) then begin
    Result := CloseReason(Code);
    Exit;
  end;
  if Code = 3 then begin
    RequestMode := 'Legacy';
    Prompt := '当前版本的轻传正在运行。' + #13#10#13#10 +
      '旧版无法自动检查传输和未保存的设置。请先确认文件已传完、设置已保存。' + #13#10 +
      '点击「确定」将请求轻传退出并继续安装。';
  end else begin
    RequestMode := 'Request';
    Prompt := '关闭轻传并继续安装？' + #13#10#13#10 +
      '点击「确定」后将自动退出轻传。有传输任务、暂存文件或未保存的设置时，安装会暂停。';
  end;
  if SuppressibleMsgBox(Prompt, mbConfirmation, MB_OKCANCEL, IDCANCEL) <> IDOK then begin
    Result := '已暂停安装，轻传保持运行。';
    Exit;
  end;
  Code := ClientCommand(RequestMode);
  Log('QingDrop close ' + RequestMode + ': ' + IntToStr(Code));
  if WaitForTransferClient(20) then Exit;
  Result := CloseReason(Code);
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
  Result := (not Failed) and (not ManualLaunch);
end;

function SetupOption(const Flag: String): Boolean;
var I: Integer;
begin
  Result := True;
  for I := 1 to ParamCount do
    if CompareText(ParamStr(I), Flag) = 0 then Exit;
  Result := False;
end;

function InstallerStartsClient: Boolean;
begin
  { Old GPUI helpers also restart the client, but only passed /SILENT
    /NORESTART. Preserve /SHOWAPP and unattended /VERYSILENT installs. }
  Result := WizardSilent and CanStart and (not SetupOption('/QDRELAUNCHBYCLIENT')) and
    (SetupOption('/SHOWAPP') or (not SetupOption('/SILENT')) or (not SetupOption('/NORESTART')));
end;

#ifndef Fixture
function StandardLauncher: Boolean;
var Code: Integer;
begin
  { With an already elevated caller (including older updaters), even
    runasoriginaluser would launch an administrator desktop process.
    Probe the original caller's token, never Setup's elevated token. }
  Result := ExecAsOriginalUser(ExpandConstant('{win}\System32\WindowsPowerShell\v1.0\powershell.exe'),
    '-NoProfile -NonInteractive -Command "$p = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent()); if ($p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { exit 1 }; exit 0"',
    ExpandConstant('{win}'), SW_HIDE, ewWaitUntilTerminated, Code) and (Code = 0);
end;
#endif

function ClientArgs(Param: String): String;
begin
  Result := '';
  if FileExists(ExpandConstant('{app}\lan-share-only')) then Result := '--settings';
end;

function GetCustomSetupExitCode: Integer;
begin
  if Failed then Result := 1 else Result := 0;
end;

{ Only allow known milestones into the wizard. Console lines can contain
  user-specific paths, remote URLs and arbitrary diagnostic content. }
procedure ServiceProgress(const Title, Hint: String);
begin
  ServiceStage := Title;
  WizardForm.StatusLabel.Caption := '正在' + Title + '…';
  WizardForm.FilenameLabel.Caption := Hint;
  WizardForm.StatusLabel.Repaint;
  WizardForm.FilenameLabel.Repaint;
  Log('QingDrop setup stage: ' + Title);
end;

procedure ServiceOutput(const S: String; const Error, FirstLine: Boolean);
var Line: String;
begin
  if Error then begin
    Log('QingDrop could not read further setup output');
    Exit;
  end;
  Line := Trim(S);
  if Line = 'QINGDROP:ADAPTER' then
    ServiceProgress('检查无线网卡', '')
  else if Line = 'QINGDROP:BIND' then
    ServiceProgress('更新 AirDrop 服务路径', '')
  else if Line = 'stop an earlier QingDrop service' then
    ServiceProgress('检查 AirDrop 服务状态', '')
  else if Pos('fetch Wi-Fi firmware matching this PC', Line) = 1 then
    ServiceProgress('准备无线网卡固件', '正在校验安装包内的固件。')
  else if Pos('configure one-shot Wi-Fi recovery', Line) = 1 then
    ServiceProgress('配置 Wi-Fi 恢复任务', '')
  else if Pos('configure ', Line) = 1 then
    ServiceProgress('配置传输组件', '')
  else if Line = 'QINGDROP:DRIVER-CHECK' then
    ServiceProgress('检查网络驱动', '正在核对驱动版本、签名和系统中的驱动文件。')
  else if Line = 'QINGDROP:DRIVER-READY' then
    ServiceProgress('网络驱动已就绪', '已保留当前驱动。')
  else if Pos('sign the driver packages', Line) = 1 then
    ServiceProgress('签署网络驱动', '')
  else if Pos('add the driver packages to the store', Line) = 1 then
    ServiceProgress('安装网络驱动', '')
  else if Pos('nekodrop''s own TAP adapter', Line) = 1 then
    ServiceProgress('配置虚拟网卡', 'Wi-Fi 可能短暂断开。')
  else if Pos('firewall: AirDrop', Line) = 1 then
    ServiceProgress('配置防火墙规则', '')
  else if Pos('leave AirDrop stopped for LAN sharing', Line) = 1 then
    ServiceProgress('配置局域网传输', '')
  else if Pos('install NekoDropService (LocalSystem)', Line) = 1 then
    ServiceProgress('启动 AirDrop 服务', '')
  else if Line = 'QingDrop platform is installed.' then
    ServiceProgress('确认服务状态', '');
end;

function ServiceIssue: String;
begin
  Result := '未能完成「' + ServiceStage + '」。';
  if ServiceStage = '准备无线网卡固件' then
    Result := Result + '请检查安装包完整性和可用磁盘空间。'
  else if ServiceStage = '配置防火墙规则' then
    Result := Result + '请检查 Windows 防火墙服务是否正常。'
  else if (ServiceStage = '签署网络驱动') or (ServiceStage = '安装网络驱动') then
    Result := Result + '请检查 Windows 是否提示驱动不兼容。';
  if Primary then
    Result := Result + #13#10 + '请重新运行轻传安装程序以重试。'
  else
    Result := Result + #13#10 + '可在轻传的「Wi-Fi」页面重试。';
end;

#ifndef Fixture
function RunPlatform(const Script, Options, InitialStage: String): Integer;
var Code: Integer;
begin
  Result := 1;
  ServiceProgress(InitialStage, '');
  WizardForm.ProgressGauge.Style := npbstMarquee;
  try
    try
      if ExecAndLogOutput(PowerShellPath,
          '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + Script + '" ' + Options,
          '', SW_HIDE, ewWaitUntilTerminated, Code, @ServiceOutput) then
        Result := Code;
    except
      Log('QingDrop setup output error: ' + GetExceptionMessage);
    end;
  finally
    WizardForm.ProgressGauge.Style := npbstNormal;
    WizardForm.FilenameLabel.Caption := '';
    if Result <> 0 then WizardForm.StatusLabel.Caption := '系统组件配置未完成';
  end;
end;
#else
procedure CheckServiceProgress;
begin
  ServiceOutput('QINGDROP:DRIVER-CHECK', False, True);
  if ServiceStage <> '检查网络驱动' then RaiseException('Missing driver check status');
  ServiceOutput('QINGDROP:DRIVER-READY', False, False);
  if ServiceStage <> '网络驱动已就绪' then RaiseException('Missing driver reuse status');
  ServiceOutput('  fetch Wi-Fi firmware matching this PC (SHA-256 verified)', False, True);
  ServiceOutput('unrecognized diagnostic line', False, False);
  if (ServiceStage <> '准备无线网卡固件') or (Pos('安装包', ServiceIssue) = 0) or
      (WizardForm.FilenameLabel.Caption = '') then RaiseException('Missing firmware status');
  ServiceOutput('  install NekoDropService (LocalSystem) and start it if enabled', False, False);
  if (ServiceStage <> '启动 AirDrop 服务') or (WizardForm.FilenameLabel.Caption <> '') then
    RaiseException('Incorrect service status');
  ServiceOutput('  configure one-shot Wi-Fi recovery after an interrupted handoff', False, False);
  if ServiceStage <> '配置 Wi-Fi 恢复任务' then RaiseException('Missing recovery task status');
  Log('QingDrop setup progress checks OK');
end;
#endif

procedure CurStepChanged(CurStep: TSetupStep);
var Args, Watcher: String; Data: AnsiString; Code: Integer;
begin
  if CurStep <> ssPostInstall then Exit;
  if Primary then begin
#ifdef Fixture
    if ExpandConstant('{param:QINGTEST|no}') = 'yes' then CheckServiceProgress;
    if not RegWriteStringValue(Hive, ServiceKey, 'ImagePath', ServiceImage(ExpandConstant('{app}'))) then RaiseException('fixture service');
    SetSharedDefaults;
#else
    Code := RunPlatform(ExpandConstant('{tmp}\nekodrop-stage\install.ps1'),
      '-Target "' + ExpandConstant('{app}') + '" -Modules auto', '检查无线网卡');
    Failed := Code <> 0;
    if Failed then begin
      SuppressibleMsgBox('轻传安装未完成' + #13#10#13#10 + ServiceIssue, mbError, MB_OK, IDOK);
      Exit;
    end;
#endif
    { A previously interrupted recovery may have already rebound the service.
      Forget the pending repair only after this installation succeeds. }
    if ServiceIsOurs and (not RegKeyExists(Hive, HostKey)) and
       RegQueryStringValue(Hive, OwnerKey, 'RecoveryPending', Args) and
       (CompareText(Args, ExpandConstant('{app}')) = 0) then
      RegDeleteValue(Hive, OwnerKey, 'RecoveryPending');
  end else begin
    SetSharedDefaults;
    { Service still registered after the old app was uninstalled. Only the
      trusted recovery helper may determine whether the old image is gone. }
    if (not RegKeyExists(Hive, HostKey)) and RegKeyExists(Hive, ServiceKey) and
        (not ServiceIsOurs) then begin
#ifdef Fixture
      Log('QingDrop inspect remaining registration');
#else
      Code := RunPlatform(ExpandConstant('{app}\RepairService.ps1'), '-AfterSetup',
        '检查旧版 AirDrop 服务');
      Log('QingDrop service recovery returned ' + IntToStr(Code));
      if Code <> 0 then begin
        RepairIncomplete := True;
        case Code of
          11: Args := '没有找到支持 AirDrop 的无线网卡。其他传输方式仍可使用。';
          13: Args := '服务已被禁用，已保留 Windows 中的设置。';
          15, 18, 21, 23: Args := '旧服务正在运行或尚未移除。请重启电脑，再到轻传的 Wi-Fi 页面修复。';
          22: Args := '旧目录中仍有程序或卸载文件。请完成旧版卸载后再修复。';
          24: Args := 'Windows 未能更新服务路径。请重启电脑后在轻传的「Wi-Fi」页面重试。';
          25: Args := ServiceIssue;
        else
          Args := '已保留原配置。请打开轻传，在 Wi-Fi 页面查看详情并修复。';
        end;
        SuppressibleMsgBox('AirDrop 暂不可用' + #13#10#13#10 + Args, mbInformation, MB_OK, IDOK);
      end;
#endif
    end;
  end;
#ifdef Fixture
  ManualLaunch := SetupOption('/TESTELEVATED');
  if InstallerStartsClient then Log('QingDrop fixture: silent launch')
  else Log('QingDrop fixture: no silent launch');
#else
  ManualLaunch := not StandardLauncher;
  if ManualLaunch then begin
    Log('QingDrop: no standard user launch available');
    Exit;
  end;
  Watcher := ExpandConstant('{app}\nekodrop-flclash-link.exe');
  if FileExists(Watcher) and LoadStringFromFile(ExpandConstant('{app}\modules.json'), Data) then
    if Pos('"clash"', String(Data)) > 0 then
      ExecAsOriginalUser(Watcher, '--enable', ExpandConstant('{app}'), SW_HIDE, ewNoWait, Code);
  if InstallerStartsClient then begin
    Args := '--background';
    if SetupOption('/SHOWAPP') then Args := ClientArgs('');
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
  RegDeleteValue(Hive, OwnerKey, 'RecoveryPending');
  RegDeleteValue(Hive, OwnerKey, 'DriverReceipt');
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
