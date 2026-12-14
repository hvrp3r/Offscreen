; Installer of the TV client and the core. Compiled by package-windows.ps1.
[Setup]
AppId={{6F1C9B52-3E7A-4D0B-9C4E-2A8F5D1B7E93}
AppName=Offscreen
AppVersion={#Version}
AppPublisher=Offscreen contributors
AppPublisherURL=https://github.com/hvrp3r/Offscreen
DefaultDirName={autopf}\Offscreen
DisableProgramGroupPage=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputBaseFilename=offscreen-{#Version}-windows-x64-setup
UninstallDisplayIcon={app}\tv\offscreen_tv.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked

[Files]
Source: "{#Stage}\tv\*"; DestDir: "{app}\tv"; Flags: recursesubdirs ignoreversion
Source: "{#Stage}\core\*"; DestDir: "{app}\core"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{autoprograms}\Offscreen"; Filename: "{app}\tv\offscreen_tv.exe"; WorkingDir: "{app}\tv"
Name: "{autoprograms}\Offscreen Server"; Filename: "{app}\core\offscreen-core.exe"; Parameters: "--Server:Listen=Network"; WorkingDir: "{app}\core"

[InstallDelete]
Type: files; Name: "{autoprograms}\Offscreen Core.lnk"
Name: "{autodesktop}\Offscreen"; Filename: "{app}\tv\offscreen_tv.exe"; WorkingDir: "{app}\tv"; Tasks: desktopicon

[Run]
Filename: "{app}\tv\offscreen_tv.exe"; Description: "{cm:LaunchProgram,Offscreen}"; Flags: nowait postinstall skipifsilent
