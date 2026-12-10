; Build through: dart run tool/build_windows_installer.dart
; Only application payload and shortcuts are owned by this installer.
#ifndef AppVersion
  #error AppVersion must be supplied by the Dart packaging command.
#endif
#ifndef WindowsVersion
  #error WindowsVersion must be supplied by the Dart packaging command.
#endif
#ifndef SourceDir
  #error SourceDir must identify the validated, staged x64 Release bundle.
#endif
#ifndef OutputDir
  #error OutputDir must be supplied by the Dart packaging command.
#endif
#ifndef OutputBaseName
  #error OutputBaseName must be supplied by the Dart packaging command.
#endif
#ifndef InstallerAppId
  #define InstallerAppId "ce99ca45-fdcf-4d6f-8f1c-74f7dd3b086b"
#endif
#define AppName "不白写作"
#define AppDirName "No White Writer"
#define AppExeName "no_white_writer.exe"

#if GetVersionNumbersString(SourceDir + "\" + AppExeName) != WindowsVersion
  #error Executable version does not match pubspec.yaml. Rebuild Windows Release.
#endif

[Setup]
AppId={{{#InstallerAppId}}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=com.usersigma
AppVerName={#AppName} {#AppVersion}
VersionInfoVersion={#WindowsVersion}
VersionInfoDescription={#AppName} Setup
DefaultDirName={autopf}\{#AppDirName}
AppendDefaultDirName=yes
DefaultGroupName=不白写作
UsePreviousAppDir=yes
PrivilegesRequired=admin
PrivilegesRequiredOverridesAllowed=dialog commandline
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
DisableProgramGroupPage=yes
AllowNoIcons=yes
CloseApplications=no
RestartApplications=no
UninstallRestartComputer=no
UninstallDisplayIcon={app}\{#AppExeName}
SetupIconFile=..\windows\runner\resources\app_icon.ico
LicenseFile=..\LICENSE
OutputDir={#OutputDir}
OutputBaseFilename={#OutputBaseName}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
LanguageDetectionMethod=uilanguage
ShowLanguageDialog=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "chinesesimplified"; MessagesFile: "languages\ChineseSimplified.isl"
Name: "chinesetraditional"; MessagesFile: "languages\ChineseTraditional.isl"
#if FileExists(CompilerPath + "Languages\Arabic.isl")
Name: "arabic"; MessagesFile: "compiler:Languages\Arabic.isl"
#endif
#if FileExists(CompilerPath + "Languages\Armenian.isl")
Name: "armenian"; MessagesFile: "compiler:Languages\Armenian.isl"
#endif
#if FileExists(CompilerPath + "Languages\BrazilianPortuguese.isl")
Name: "brazilianportuguese"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"
#endif
#if FileExists(CompilerPath + "Languages\Bulgarian.isl")
Name: "bulgarian"; MessagesFile: "compiler:Languages\Bulgarian.isl"
#endif
#if FileExists(CompilerPath + "Languages\Catalan.isl")
Name: "catalan"; MessagesFile: "compiler:Languages\Catalan.isl"
#endif
#if FileExists(CompilerPath + "Languages\Corsican.isl")
Name: "corsican"; MessagesFile: "compiler:Languages\Corsican.isl"
#endif
#if FileExists(CompilerPath + "Languages\Czech.isl")
Name: "czech"; MessagesFile: "compiler:Languages\Czech.isl"
#endif
#if FileExists(CompilerPath + "Languages\Danish.isl")
Name: "danish"; MessagesFile: "compiler:Languages\Danish.isl"
#endif
#if FileExists(CompilerPath + "Languages\Dutch.isl")
Name: "dutch"; MessagesFile: "compiler:Languages\Dutch.isl"
#endif
#if FileExists(CompilerPath + "Languages\Finnish.isl")
Name: "finnish"; MessagesFile: "compiler:Languages\Finnish.isl"
#endif
#if FileExists(CompilerPath + "Languages\French.isl")
Name: "french"; MessagesFile: "compiler:Languages\French.isl"
#endif
#if FileExists(CompilerPath + "Languages\German.isl")
Name: "german"; MessagesFile: "compiler:Languages\German.isl"
#endif
#if FileExists(CompilerPath + "Languages\Hebrew.isl")
Name: "hebrew"; MessagesFile: "compiler:Languages\Hebrew.isl"
#endif
#if FileExists(CompilerPath + "Languages\Hungarian.isl")
Name: "hungarian"; MessagesFile: "compiler:Languages\Hungarian.isl"
#endif
#if FileExists(CompilerPath + "Languages\Italian.isl")
Name: "italian"; MessagesFile: "compiler:Languages\Italian.isl"
#endif
#if FileExists(CompilerPath + "Languages\Japanese.isl")
Name: "japanese"; MessagesFile: "compiler:Languages\Japanese.isl"
#endif
#if FileExists(CompilerPath + "Languages\Korean.isl")
Name: "korean"; MessagesFile: "compiler:Languages\Korean.isl"
#endif
#if FileExists(CompilerPath + "Languages\Norwegian.isl")
Name: "norwegian"; MessagesFile: "compiler:Languages\Norwegian.isl"
#endif
#if FileExists(CompilerPath + "Languages\Polish.isl")
Name: "polish"; MessagesFile: "compiler:Languages\Polish.isl"
#endif
#if FileExists(CompilerPath + "Languages\Portuguese.isl")
Name: "portuguese"; MessagesFile: "compiler:Languages\Portuguese.isl"
#endif
#if FileExists(CompilerPath + "Languages\Russian.isl")
Name: "russian"; MessagesFile: "compiler:Languages\Russian.isl"
#endif
#if FileExists(CompilerPath + "Languages\Slovak.isl")
Name: "slovak"; MessagesFile: "compiler:Languages\Slovak.isl"
#endif
#if FileExists(CompilerPath + "Languages\Slovenian.isl")
Name: "slovenian"; MessagesFile: "compiler:Languages\Slovenian.isl"
#endif
#if FileExists(CompilerPath + "Languages\Spanish.isl")
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"
#endif
#if FileExists(CompilerPath + "Languages\Swedish.isl")
Name: "swedish"; MessagesFile: "compiler:Languages\Swedish.isl"
#endif
#if FileExists(CompilerPath + "Languages\Tamil.isl")
Name: "tamil"; MessagesFile: "compiler:Languages\Tamil.isl"
#endif
#if FileExists(CompilerPath + "Languages\Thai.isl")
Name: "thai"; MessagesFile: "compiler:Languages\Thai.isl"
#endif
#if FileExists(CompilerPath + "Languages\Turkish.isl")
Name: "turkish"; MessagesFile: "compiler:Languages\Turkish.isl"
#endif
#if FileExists(CompilerPath + "Languages\Ukrainian.isl")
Name: "ukrainian"; MessagesFile: "compiler:Languages\Ukrainian.isl"
#endif

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\不白写作"; Filename: "{app}\{#AppExeName}"; WorkingDir: "{app}"
Name: "{autodesktop}\不白写作"; Filename: "{app}\{#AppExeName}"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExeName}"; WorkingDir: "{app}"; Description: "{cm:LaunchApp}"; Flags: nowait postinstall skipifsilent unchecked

[CustomMessages]
; English (default fallback for other system languages)
LaunchApp=Launch No White Writer
CloseAppFirst=Please save your work and close No White Writer, then retry. The installed executable is busy or cannot be replaced.
InstallDirPageTitle=Select Install Location
InstallDirPageDesc=Choose how and where No White Writer should be installed.
InstallDirAdminOption=Default (Administrator)
InstallDirAdminNote=Selecting this option will restart Setup with administrator privileges.
InstallDirUserOption=User install (Current user)
InstallDirCustomOption=Custom folder
InstallDirCustomHint=Installs into the "No White Writer" subfolder inside the selected folder (created automatically if missing).
InstallDirBrowse=Browse...
InstallDirBrowsePrompt=Select the base folder. No White Writer will be installed into its "No White Writer" subfolder.
InstallDirTargetPrefix=Target folder: 
InstallDirTargetEmpty=Please select a valid folder.
InstallDirCustomInvalid=Please select a valid absolute folder path.
AdminElevationPrompt=Installing to Program Files requires administrator privileges. Restart Setup as administrator now?
AdminElevationFailed=Could not restart Setup with administrator privileges. Please run Setup as administrator, or choose User install / Custom folder.

; Simplified Chinese
chinesesimplified.LaunchApp=运行 不白写作
chinesesimplified.CloseAppFirst=请先在不白写作中保存作品并退出，然后重试。程序文件正被使用，或当前用户没有替换权限。
chinesesimplified.InstallDirPageTitle=选择安装目录
chinesesimplified.InstallDirPageDesc=请选择不白写作的安装方式和目标文件夹。
chinesesimplified.InstallDirAdminOption=默认安装（管理员权限）
chinesesimplified.InstallDirAdminNote=选择此项将请求管理员权限重新启动安装程序。
chinesesimplified.InstallDirUserOption=用户安装（当前用户）
chinesesimplified.InstallDirCustomOption=自定义安装
chinesesimplified.InstallDirCustomHint=选择安装文件夹后，将安装至其中的 No White Writer 文件夹（若不存在则自动生成）。
chinesesimplified.InstallDirBrowse=浏览...
chinesesimplified.InstallDirBrowsePrompt=请选择目标文件夹，程序将安装到该文件夹下的 No White Writer 子文件夹中。
chinesesimplified.InstallDirTargetPrefix=实际安装路径：
chinesesimplified.InstallDirTargetEmpty=请选择一个有效的安装文件夹。
chinesesimplified.InstallDirCustomInvalid=请选择有效的绝对路径文件夹。
chinesesimplified.AdminElevationPrompt=默认安装目录位于 Program Files，需要管理员权限。是否立即以管理员权限重新启动安装程序？
chinesesimplified.AdminElevationFailed=未能以管理员权限启动安装程序。请右键安装程序选择“以管理员身份运行”，或改选用户安装／自定义安装。

; Traditional Chinese
chinesetraditional.LaunchApp=執行 不白寫作
chinesetraditional.CloseAppFirst=請先在不白寫作中儲存作品並退出，然後重試。程式檔案正被使用，或目前使用者沒有替換權限。
chinesetraditional.InstallDirPageTitle=選擇安裝目錄
chinesetraditional.InstallDirPageDesc=請選擇不白寫作的安裝方式與目標資料夾。
chinesetraditional.InstallDirAdminOption=預設安裝（系統管理員權限）
chinesetraditional.InstallDirAdminNote=選擇此項將請求系統管理員權限重新啟動安裝程式。
chinesetraditional.InstallDirUserOption=使用者安裝（目前使用者）
chinesetraditional.InstallDirCustomOption=自訂安裝
chinesetraditional.InstallDirCustomHint=選擇安裝資料夾後，將安裝至其中的 No White Writer 資料夾（若不存在則自動建立）。
chinesetraditional.InstallDirBrowse=瀏覽...
chinesetraditional.InstallDirBrowsePrompt=請選擇目標資料夾，程式將安裝至該資料夾下的 No White Writer 子資料夾中。
chinesetraditional.InstallDirTargetPrefix=實際安裝路徑：
chinesetraditional.InstallDirTargetEmpty=請選擇有效的安裝資料夾。
chinesetraditional.InstallDirCustomInvalid=請選擇有效的絕對路徑資料夾。
chinesetraditional.AdminElevationPrompt=預設安裝目錄位於 Program Files，需要系統管理員權限。是否立即以系統管理員權限重新啟動安裝程式？
chinesetraditional.AdminElevationFailed=未能以系統管理員權限啟動安裝程式。請右鍵安裝程式選擇「以系統管理員身分執行」，或改選使用者安裝／自訂安裝。

[Code]
const
  WM_CLOSE = $0010;

var
  InstallDirPage: TWizardPage;
  AdminDirRadio: TNewRadioButton;
  AdminPathLabel: TNewStaticText;
  AdminNoteLabel: TNewStaticText;
  UserDirRadio: TNewRadioButton;
  UserPathLabel: TNewStaticText;
  CustomDirRadio: TNewRadioButton;
  CustomHintLabel: TNewStaticText;
  CustomDirEdit: TNewEdit;
  CustomDirBrowseButton: TNewButton;
  CustomResolvedLabel: TNewStaticText;
  RestartingElevated: Boolean;

function GetAdminInstallDir(): String;
begin
  Result := ExpandConstant('{commonpf}\{#AppDirName}');
end;

function GetUserInstallDir(): String;
begin
  Result := ExpandConstant('{localappdata}\Programs\{#AppDirName}');
end;

function IsAbsolutePath(const Path: String): Boolean;
begin
  Result :=
    ((Length(Path) >= 3) and (Path[2] = ':') and (Path[3] = '\')) or
    ((Length(Path) >= 2) and (Path[1] = '\') and (Path[2] = '\'));
end;

function ResolveCustomInstallDir(const RawDir: String): String;
var
  Cleaned: String;
begin
  Cleaned := Trim(RawDir);
  if Cleaned = '' then
  begin
    Result := '';
    Exit;
  end;
  StringChangeEx(Cleaned, '/', '\', True);
  Cleaned := RemoveBackslashUnlessRoot(Cleaned);
  if SameText(ExtractFileName(RemoveBackslash(Cleaned)), '{#AppDirName}') then
    Result := RemoveBackslash(Cleaned)
  else
    Result := AddBackslash(Cleaned) + '{#AppDirName}';
end;

procedure UpdateInstallDirControls();
var
  IsCustom: Boolean;
  Resolved: String;
begin
  IsCustom := CustomDirRadio.Checked;
  CustomDirEdit.Enabled := IsCustom;
  CustomDirBrowseButton.Enabled := IsCustom;
  Resolved := ResolveCustomInstallDir(CustomDirEdit.Text);
  if Resolved <> '' then
    CustomResolvedLabel.Caption := CustomMessage('InstallDirTargetPrefix') + Resolved
  else
    CustomResolvedLabel.Caption := CustomMessage('InstallDirTargetEmpty');
end;

procedure OnInstallDirOptionClick(Sender: TObject);
begin
  UpdateInstallDirControls();
end;

procedure OnCustomDirEditChange(Sender: TObject);
begin
  UpdateInstallDirControls();
end;

procedure OnCustomDirBrowseClick(Sender: TObject);
var
  Dir: String;
begin
  Dir := Trim(CustomDirEdit.Text);
  if BrowseForFolder(CustomMessage('InstallDirBrowsePrompt'), Dir, True) then
  begin
    CustomDirEdit.Text := Dir;
    CustomDirRadio.Checked := True;
    UpdateInstallDirControls();
  end;
end;

procedure InitializeWizard();
var
  NextTop: Integer;
  InitialDir: String;
  AdminDir: String;
  UserDir: String;
begin
  RestartingElevated := False;
  AdminDir := GetAdminInstallDir();
  UserDir := GetUserInstallDir();

  InstallDirPage := CreateCustomPage(
    wpLicense,
    CustomMessage('InstallDirPageTitle'),
    CustomMessage('InstallDirPageDesc')
  );

  AdminDirRadio := TNewRadioButton.Create(InstallDirPage);
  AdminDirRadio.Parent := InstallDirPage.Surface;
  AdminDirRadio.Left := 0;
  AdminDirRadio.Top := ScaleY(4);
  AdminDirRadio.Width := InstallDirPage.SurfaceWidth;
  AdminDirRadio.Height := ScaleY(17);
  AdminDirRadio.Caption := CustomMessage('InstallDirAdminOption');
  AdminDirRadio.OnClick := @OnInstallDirOptionClick;

  AdminPathLabel := TNewStaticText.Create(InstallDirPage);
  AdminPathLabel.Parent := InstallDirPage.Surface;
  AdminPathLabel.Left := ScaleX(20);
  AdminPathLabel.Top := AdminDirRadio.Top + AdminDirRadio.Height + ScaleY(2);
  AdminPathLabel.Width := InstallDirPage.SurfaceWidth - ScaleX(20);
  AdminPathLabel.Caption := AdminDir;
  NextTop := AdminPathLabel.Top + AdminPathLabel.Height;

  if not IsAdminInstallMode then
  begin
    AdminNoteLabel := TNewStaticText.Create(InstallDirPage);
    AdminNoteLabel.Parent := InstallDirPage.Surface;
    AdminNoteLabel.Left := ScaleX(20);
    AdminNoteLabel.Top := NextTop + ScaleY(2);
    AdminNoteLabel.Width := InstallDirPage.SurfaceWidth - ScaleX(20);
    AdminNoteLabel.WordWrap := True;
    AdminNoteLabel.AutoSize := True;
    AdminNoteLabel.Caption := CustomMessage('InstallDirAdminNote');
    NextTop := AdminNoteLabel.Top + AdminNoteLabel.Height;
  end;

  UserDirRadio := TNewRadioButton.Create(InstallDirPage);
  UserDirRadio.Parent := InstallDirPage.Surface;
  UserDirRadio.Left := 0;
  UserDirRadio.Top := NextTop + ScaleY(10);
  UserDirRadio.Width := InstallDirPage.SurfaceWidth;
  UserDirRadio.Height := ScaleY(17);
  UserDirRadio.Caption := CustomMessage('InstallDirUserOption');
  UserDirRadio.OnClick := @OnInstallDirOptionClick;

  UserPathLabel := TNewStaticText.Create(InstallDirPage);
  UserPathLabel.Parent := InstallDirPage.Surface;
  UserPathLabel.Left := ScaleX(20);
  UserPathLabel.Top := UserDirRadio.Top + UserDirRadio.Height + ScaleY(2);
  UserPathLabel.Width := InstallDirPage.SurfaceWidth - ScaleX(20);
  UserPathLabel.Caption := UserDir;

  CustomDirRadio := TNewRadioButton.Create(InstallDirPage);
  CustomDirRadio.Parent := InstallDirPage.Surface;
  CustomDirRadio.Left := 0;
  CustomDirRadio.Top := UserPathLabel.Top + UserPathLabel.Height + ScaleY(10);
  CustomDirRadio.Width := InstallDirPage.SurfaceWidth;
  CustomDirRadio.Height := ScaleY(17);
  CustomDirRadio.Caption := CustomMessage('InstallDirCustomOption');
  CustomDirRadio.OnClick := @OnInstallDirOptionClick;

  CustomHintLabel := TNewStaticText.Create(InstallDirPage);
  CustomHintLabel.Parent := InstallDirPage.Surface;
  CustomHintLabel.Left := ScaleX(20);
  CustomHintLabel.Top := CustomDirRadio.Top + CustomDirRadio.Height + ScaleY(2);
  CustomHintLabel.Width := InstallDirPage.SurfaceWidth - ScaleX(20);
  CustomHintLabel.WordWrap := True;
  CustomHintLabel.AutoSize := True;
  CustomHintLabel.Caption := CustomMessage('InstallDirCustomHint');

  CustomDirEdit := TNewEdit.Create(InstallDirPage);
  CustomDirEdit.Parent := InstallDirPage.Surface;
  CustomDirEdit.Left := ScaleX(20);
  CustomDirEdit.Top := CustomHintLabel.Top + CustomHintLabel.Height + ScaleY(6);
  CustomDirEdit.Width := InstallDirPage.SurfaceWidth - ScaleX(20) - ScaleX(116);
  CustomDirEdit.OnChange := @OnCustomDirEditChange;

  CustomDirBrowseButton := TNewButton.Create(InstallDirPage);
  CustomDirBrowseButton.Parent := InstallDirPage.Surface;
  CustomDirBrowseButton.Left := CustomDirEdit.Left + CustomDirEdit.Width + ScaleX(8);
  CustomDirBrowseButton.Top := CustomDirEdit.Top - ScaleY(1);
  CustomDirBrowseButton.Width := ScaleX(108);
  CustomDirBrowseButton.Height := ScaleY(23);
  CustomDirBrowseButton.Caption := CustomMessage('InstallDirBrowse');
  CustomDirBrowseButton.OnClick := @OnCustomDirBrowseClick;

  CustomResolvedLabel := TNewStaticText.Create(InstallDirPage);
  CustomResolvedLabel.Parent := InstallDirPage.Surface;
  CustomResolvedLabel.Left := ScaleX(20);
  CustomResolvedLabel.Top := CustomDirEdit.Top + CustomDirEdit.Height + ScaleY(6);
  CustomResolvedLabel.Width := InstallDirPage.SurfaceWidth - ScaleX(20);
  CustomResolvedLabel.WordWrap := True;
  CustomResolvedLabel.AutoSize := True;

  InitialDir := RemoveBackslashUnlessRoot(Trim(WizardForm.DirEdit.Text));
  if SameText(InitialDir, AdminDir) then
    AdminDirRadio.Checked := True
  else if SameText(InitialDir, UserDir) then
    UserDirRadio.Checked := True
  else
  begin
    CustomDirRadio.Checked := True;
    CustomDirEdit.Text := InitialDir;
  end;

  UpdateInstallDirControls();
end;

function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := (PageID = wpSelectDir);
end;

function NextButtonClick(CurPageID: Integer): Boolean;
var
  TargetDir: String;
  ErrorCode: Integer;
begin
  Result := True;
  if CurPageID <> InstallDirPage.ID then
    Exit;

  if AdminDirRadio.Checked then
  begin
    if not IsAdminInstallMode then
    begin
      if MsgBox(CustomMessage('AdminElevationPrompt'), mbConfirmation, MB_YESNO) = IDYES then
      begin
        if ShellExec('runas', ExpandConstant('{srcexe}'), '/ALLUSERS', '', SW_SHOWNORMAL, ewNoWait, ErrorCode) then
        begin
          RestartingElevated := True;
          PostMessage(WizardForm.Handle, WM_CLOSE, 0, 0);
        end
        else
          MsgBox(CustomMessage('AdminElevationFailed'), mbError, MB_OK);
      end;
      Result := False;
      Exit;
    end;
    WizardForm.DirEdit.Text := GetAdminInstallDir();
  end
  else if UserDirRadio.Checked then
  begin
    WizardForm.DirEdit.Text := GetUserInstallDir();
  end
  else
  begin
    TargetDir := ResolveCustomInstallDir(CustomDirEdit.Text);
    if (TargetDir = '') or (not IsAbsolutePath(TargetDir)) then
    begin
      MsgBox(CustomMessage('InstallDirCustomInvalid'), mbError, MB_OK);
      Result := False;
      Exit;
    end;
    WizardForm.DirEdit.Text := TargetDir;
  end;
end;

procedure CancelButtonClick(CurPageID: Integer; var Cancel, Confirm: Boolean);
begin
  if RestartingElevated then
    Confirm := False;
end;

function CanReplaceApp(): Boolean;
var
  Stream: TFileStream;
  AppPath: String;
begin
  AppPath := ExpandConstant('{app}\{#AppExeName}');
  Result := True;
  if FileExists(AppPath) then
  begin
    try
      Stream := TFileStream.Create(AppPath, fmOpenReadWrite or fmShareExclusive);
      Stream.Free;
    except
      Result := False;
    end;
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  if not CanReplaceApp() then
    Result := CustomMessage('CloseAppFirst');
end;

function InitializeUninstall(): Boolean;
begin
  Result := CanReplaceApp();
  if not Result then
    SuppressibleMsgBox(CustomMessage('CloseAppFirst'), mbError, MB_OK, IDOK);
end;
