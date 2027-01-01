[Setup]
AppId=f1b0469a-0966-4c66-bd51-e37fe11962bd
AppName=${APP_DISPLAY_NAME}
AppVersion=${BUILD_NAME}
AppPublisher=cliq-ssh
AppPublisherURL=${APP_HOMEPAGE}
DefaultDirName={sd}\Program Files\cliq
OutputBaseFilename=${OUTPUT_BASE_FILENAME}
SetupIconFile="${PACKAGING_DIRECTORY}\setup-icon.ico"
Compression=lzma
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: checkedonce

[Files]
Source: "${PACKAGING_DIRECTORY}\*"; DestDir: "{app}"; Excludes: "setup-icon.ico"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\${APP_DISPLAY_NAME}"; Filename: "{app}\${EXECUTABLE_NAME}"
Name: "{autodesktop}\${APP_DISPLAY_NAME}"; Filename: "{app}\${EXECUTABLE_NAME}"; Tasks: desktopicon

[Run]
Filename: "{app}\${EXECUTABLE_NAME}"; Description: "{cm:LaunchProgram,${APP_DISPLAY_NAME}}"; Flags: nowait postinstall skipifsilent
