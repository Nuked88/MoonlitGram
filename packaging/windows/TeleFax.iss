#ifndef AppVersion
  #define AppVersion "0.1.0"
#endif
#ifndef BinaryDir
  #error BinaryDir must point to the built desktop Release directory.
#endif
#ifndef SourceRoot
  #error SourceRoot must point to the MoonlitGram repository.
#endif
#ifndef OutputDir
  #error OutputDir must point to the installer output directory.
#endif

#define AppName "MoonlitGram"
#define AppPublisher "MoonlitGram contributors"
#define AppExeName "MoonlitGram.exe"
#define AppId "7E984D98-0257-4526-AF2C-0B450E24AFD4"

[Setup]
AppId={{{#AppId}}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppPublisher}
AppCopyright={#AppPublisher}
DefaultDirName={localappdata}\Programs\{#AppName}
DefaultGroupName={#AppName}
OutputDir={#OutputDir}
OutputBaseFilename=MoonlitGramSetup-{#AppVersion}-x64
Compression=lzma2/max
SolidCompression=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=force
DisableProgramGroupPage=yes
; Ignore the TeleFax-era install dir and Start menu group, otherwise an upgrade
; keeps installing into ...\Programs\TeleFax and ...\Start Menu\Programs\TeleFax.
UsePreviousAppDir=no
UsePreviousGroup=no
UninstallDisplayName={#AppName}
UninstallDisplayIcon={app}\{#AppExeName}
WizardStyle=modern

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "italian"; MessagesFile: "compiler:Languages\Italian.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Dirs]
Name: "{localappdata}\MoonlitGram\Data"

[Files]
Source: "{#BinaryDir}\Telegram.exe"; DestDir: "{app}"; DestName: "{#AppExeName}"; Flags: ignoreversion
Source: "{#BinaryDir}\Updater.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#BinaryDir}\modules\x64\d3d\d3dcompiler_47.dll"; DestDir: "{app}\modules\x64\d3d"; Flags: ignoreversion skipifsourcedoesntexist
Source: "{#SourceRoot}\desktop\LICENSE"; DestDir: "{app}"; DestName: "LICENSE.txt"; Flags: ignoreversion
Source: "{#SourceRoot}\desktop\LEGAL"; DestDir: "{app}"; DestName: "LEGAL.txt"; Flags: ignoreversion

[InstallDelete]
Type: files; Name: "{app}\TeleFax.exe"

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExeName}"; Parameters: "-workdir ""{localappdata}\MoonlitGram\Data"""
Name: "{userdesktop}\{#AppName}"; Filename: "{app}\{#AppExeName}"; Parameters: "-workdir ""{localappdata}\MoonlitGram\Data"""; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExeName}"; Parameters: "-workdir ""{localappdata}\MoonlitGram\Data"""; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
Type: filesandordirs; Name: "{app}\modules"
Type: dirifempty; Name: "{app}"
