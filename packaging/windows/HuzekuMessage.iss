#ifndef AppSourceDir
  #error AppSourceDir must point to the Flutter Windows Release directory.
#endif

[Setup]
AppId={{9A944DA7-0A53-4E0D-90E0-4D8A5E8B4F38}
AppName=HuzekuMessage
AppVersion=0.1.0
AppPublisher=HuzekuMessage
DefaultDirName={autopf}\HuzekuMessage
DefaultGroupName=HuzekuMessage
UninstallDisplayIcon={app}\huzeku_message.exe
ArchitecturesInstallIn64BitMode=x64
OutputBaseFilename=HuzekuMessage-Setup
Compression=lzma
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional icons:"

[Files]
Source: "{#AppSourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\HuzekuMessage"; Filename: "{app}\huzeku_message.exe"
Name: "{autodesktop}\HuzekuMessage"; Filename: "{app}\huzeku_message.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\huzeku_message.exe"; Description: "Launch HuzekuMessage"; Flags: postinstall nowait skipifsilent
