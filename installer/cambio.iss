; Inno Setup script for the Cambio demo.
; Build with installer\build_installer.ps1, or compile manually after exporting
; the "CambioWindows" preset from Godot into build\windows\Cambio.exe.

#ifndef AppVersion
  #define AppVersion "0.1.0"
#endif

#define AppName "Cambio"
#define AppExeName "Cambio.exe"
#define SourceDir "..\build\windows"

[Setup]
AppId={{6F1C2B7E-3D4A-4E8B-9C5F-2A7D1E0B8C43}
AppName={#AppName} Demo
AppVersion={#AppVersion}
AppVerName={#AppName} Demo {#AppVersion}
AppPublisher=Elosies
DefaultDirName={autopf}\{#AppName} Demo
DefaultGroupName={#AppName} Demo
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\build\installer
OutputBaseFilename=CambioDemoSetup-{#AppVersion}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
UninstallDisplayIcon={app}\{#AppExeName}

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#AppName} Demo"; Filename: "{app}\{#AppExeName}"
Name: "{group}\{cm:UninstallProgram,{#AppName} Demo}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#AppName} Demo"; Filename: "{app}\{#AppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExeName}"; Description: "{cm:LaunchProgram,{#AppName} Demo}"; Flags: nowait postinstall skipifsilent
