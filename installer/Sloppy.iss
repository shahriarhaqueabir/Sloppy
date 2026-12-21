; Single-folder Sloppy installer. Compile with Inno Setup 6.5.4+.
; GUI: double-click SloppySetup.exe.
; CLI: SloppySetup.exe /DIR="D:\Sloppy" /TASKS=desktopicon /VERYSILENT
; install.ps1 maps -InstallDir to /DIR= and -DesktopShortcut to /TASKS=desktopicon.
#define MyAppName "Sloppy"
#define MyAppVersion "0.5.3"
#define MyAppPublisher "shahriarhaqueabir"
#define MyAppExeName "run.vbs"
#define MyAppId "{{B8E1A0C4-6D4E-4A4B-9C7B-2F1E0D3A5B71}"

[Setup]
AppId={#MyAppId}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\Sloppy
DefaultGroupName={#MyAppName}
PrivilegesRequired=lowest
OutputDir=..\artifacts
OutputBaseFilename=SloppySetup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
DisableDirPage=no
UninstallDisplayName={#MyAppName} {#MyAppVersion}
UninstallDisplayIcon={app}\assets\sloppy.ico
SetupIconFile=..\assets\sloppy.ico
AllowNoIcons=yes

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: desktopicon; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked

[Dirs]
Name: "{app}\data"; Flags: uninsneveruninstall

[Files]
Source: "..\src\*"; DestDir: "{app}\src"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\agent\*"; DestDir: "{app}\agent"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\.opencode\*"; DestDir: "{app}\.opencode"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\tools\*"; DestDir: "{app}\tools"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\assets\*"; DestDir: "{app}\assets"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\runtime\llama-b12676-bin-win-cpu-x64\*"; DestDir: "{app}\runtime\llama-b12676-bin-win-cpu-x64"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\runtime\llama-b12676-bin-win-cuda-13.5-x64\*"; DestDir: "{app}\runtime\llama-b12676-bin-win-cuda-13.5-x64"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\runtime\whisper\*"; DestDir: "{app}\runtime\whisper"; Excludes: "models\ggml-small.bin"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\run.cmd"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\run.vbs"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\run-ps.cmd"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LICENSE"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\Sloppy"; Filename: "{sys}\wscript.exe"; Parameters: """{app}\run.vbs"""; WorkingDir: "{app}"; IconFilename: "{app}\assets\sloppy.ico"
Name: "{autodesktop}\Sloppy"; Filename: "{sys}\wscript.exe"; Parameters: """{app}\run.vbs"""; WorkingDir: "{app}"; Tasks: desktopicon; IconFilename: "{app}\assets\sloppy.ico"

[Code]
function SlopJsonString(const S: String): String;
var
  T: String;
begin
  { Backslash is not an escape character in Pascal string literals. }
  T := S;
  StringChangeEx(T, '\', '\\', True);
  StringChangeEx(T, '"', '\"', True);
  Result := '"' + T + '"';
end;

function GetPreviousSlopInstallRoot(var Root: String): Boolean;
var
  Key: String;
begin
  Result := False;
  Root := '';
  { ISPP emits doubled braces; ExpandConstant collapses them to the real GUID key. }
  Key := ExpandConstant('Software\Microsoft\Windows\CurrentVersion\Uninstall\{#MyAppId}_is1');
  if RegQueryStringValue(HKCU, Key, 'InstallLocation', Root) then
    Result := DirExists(Root)
  else if RegQueryStringValue(HKLM, Key, 'InstallLocation', Root) then
    Result := DirExists(Root);
end;

function SlopPowerShellVersionOk(const Exe: String): Boolean;
var
  VersionMS, VersionLS: Cardinal;
  Major, Minor: Cardinal;
  ResultCode: Integer;
begin
  Result := False;
  if not FileExists(Exe) then Exit;
  { A Store-installed pwsh is an execution alias: FileExists is true but
    GetVersionNumbers cannot read a version from it. Ask the binary itself
    when the file metadata is unusable. }
  if GetVersionNumbers(Exe, VersionMS, VersionLS) then
  begin
    Major := VersionMS shr 16;
    Minor := VersionMS and $FFFF;
    { The app declares #requires 7.6; an older 7.x must not count as ready. }
    Result := (Major > 7) or ((Major = 7) and (Minor >= 6));
    Exit;
  end;
  if Exec(Exe,
          '-NoProfile -NonInteractive -Command "if ($PSVersionTable.PSVersion.Major -gt 7 -or ($PSVersionTable.PSVersion.Major -eq 7 -and $PSVersionTable.PSVersion.Minor -ge 6)) { exit 0 } else { exit 1 }"',
          '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
    Result := (ResultCode = 0);
end;

function LocateSlopPowerShell: String;
var
  Candidate: String;
begin
  Result := '';
  { FileSearch is an Inno support function. }
  Candidate := FileSearch('pwsh.exe', GetEnv('Path'));
  if SlopPowerShellVersionOk(Candidate) then
  begin
    Result := Candidate;
    Exit;
  end;
  Candidate := AddBackslash(GetEnv('ProgramFiles')) + 'PowerShell\7\pwsh.exe';
  if SlopPowerShellVersionOk(Candidate) then
  begin
    Result := Candidate;
    Exit;
  end;
  Candidate := AddBackslash(GetEnv('LOCALAPPDATA')) + 'Programs\PowerShell\7\pwsh.exe';
  if SlopPowerShellVersionOk(Candidate) then Result := Candidate;
end;

function EnsureSlopPowerShell: Boolean;
var
  ResultCode: Integer;
begin
  if LocateSlopPowerShell <> '' then
  begin
    Result := True;
    Exit;
  end;
  if not Exec('winget.exe',
              'install --id Microsoft.PowerShell --silent --accept-package-agreements --accept-source-agreements',
              '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
  begin
    Result := False;
    Exit;
  end;
  Result := LocateSlopPowerShell <> '';
end;

procedure WriteSlopInstallMarker;
var
  Marker: String;
  Previous: String;
begin
  Marker := AddBackslash(ExpandConstant('{app}')) + '.sloppy-install.json';
  if GetPreviousSlopInstallRoot(Previous) and (Pos(ExpandConstant('{app}'), Previous) <> 1) then
    SaveStringToFile(Marker,
      '{ "version": 1, "appVersion": ' + SlopJsonString('{#MyAppVersion}') +
      ', "root": ' + SlopJsonString(ExpandConstant('{app}')) +
      ', "upgradedFrom": ' + SlopJsonString(Previous) + ' }', False)
  else
    SaveStringToFile(Marker,
      '{ "version": 1, "appVersion": ' + SlopJsonString('{#MyAppVersion}') +
      ', "root": ' + SlopJsonString(ExpandConstant('{app}')) + ' }', False);
end;

procedure FetchSlopAssets;
var
  PowerShellExe: String;
  Params: String;
  ResultCode: Integer;
begin
  PowerShellExe := LocateSlopPowerShell;
  Params := '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' +
            AddBackslash(ExpandConstant('{app}')) + 'tools\slop-fetch-assets.ps1" -InstallRoot "' +
            ExpandConstant('{app}') + '" -ManifestPath "' +
            AddBackslash(ExpandConstant('{app}')) + 'tools\slop-assets.json"';
  if not Exec(PowerShellExe, Params, ExpandConstant('{app}'), SW_HIDE,
              ewWaitUntilTerminated, ResultCode) or (ResultCode <> 0) then
  begin
    MsgBox('Sloppy could not download its models. Check your connection and re-run setup.', mbError, MB_OK);
    Abort;
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssInstall then
  begin
    if not EnsureSlopPowerShell then
    begin
      MsgBox('Sloppy needs PowerShell 7.6 or newer. Install it, then re-run setup.', mbError, MB_OK);
      Abort;
    end;
  end;
  if CurStep = ssPostInstall then
  begin
    WriteSlopInstallMarker;
    FetchSlopAssets;
  end;
end;
