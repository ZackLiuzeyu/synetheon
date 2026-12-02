; Synetheon (智谕) Windows installer — Inno Setup 6.
;   iscc /DAppVersion=1.0.0 /DSourceDir=dist\synetheon-windows-x64 /DOutputDir=dist scripts\synetheon.iss
; Installs per user (no administrator rights needed), with Start menu and optional desktop
; shortcuts and an uninstaller; Chinese or English by the system language.

#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\dist\synetheon-windows-x64"
#endif
#ifndef OutputDir
  #define OutputDir "..\dist"
#endif

[Setup]
AppId={{8C1E7A52-3F0B-4F6B-9E1C-5A7D2B9E4C11}
AppName=Synetheon
AppVerName=Synetheon {#AppVersion}
AppVersion={#AppVersion}
AppPublisher=Shanghai Punovia Technology Co., Ltd. (上海谱纳创思科技有限公司)
AppCopyright=© 2026 Shanghai Punovia Technology Co., Ltd.
VersionInfoCompany=Shanghai Punovia Technology Co., Ltd.
VersionInfoProductName=Synetheon
VersionInfoVersion={#AppVersion}
DefaultDirName={autopf}\Synetheon
DefaultGroupName=Synetheon
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#OutputDir}
OutputBaseFilename=Synetheon-Setup-{#AppVersion}-x64
SetupIconFile=..\app\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\synetheon.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
LicenseFile=..\LICENSE
CloseApplications=yes

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
#if FileExists(AddBackslash(CompilerPath) + "Languages\ChineseSimplified.isl")
Name: "zh"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"
#endif

[CustomMessages]
en.AppTitle=Synetheon
#if FileExists(AddBackslash(CompilerPath) + "Languages\ChineseSimplified.isl")
zh.AppTitle=智谕 Synetheon
#endif

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

; In-app updates run this installer silently over the installed copy (/VERYSILENT /DIR=…).
; The code folders are replaced as a whole so files a new version drops do not linger. Only code:
; 1.0.0 kept its sessions under {app}\backend\undefined\.multiagents (HOME unset on Windows),
; which 1.1.0 moves to the profile on first start, so backend\ itself is never removed.
[InstallDelete]
Type: filesandordirs; Name: "{app}\backend\adapters"
Type: filesandordirs; Name: "{app}\backend\cli"
Type: filesandordirs; Name: "{app}\backend\dashboard"
Type: filesandordirs; Name: "{app}\backend\orchestrator"
Type: filesandordirs; Name: "{app}\backend\shared"
Type: filesandordirs; Name: "{app}\backend\skills"
Type: filesandordirs; Name: "{app}\backend\node_modules"
Type: filesandordirs; Name: "{app}\data"
Type: filesandordirs; Name: "{app}\web"

[Icons]
Name: "{group}\{cm:AppTitle}"; Filename: "{app}\synetheon.exe"
Name: "{group}\{cm:UninstallProgram,Synetheon}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{cm:AppTitle}"; Filename: "{app}\synetheon.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\synetheon.exe"; Description: "{cm:LaunchProgram,Synetheon}"; Flags: nowait postinstall skipifsilent
