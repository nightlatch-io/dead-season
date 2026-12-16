; Dead Season - Windows installer (NSIS 3).
; Build on Linux:  installer/build_installer.sh  (wraps builds/windows/DeadSeason.exe)
; Installs per user (no admin prompt) to %LOCALAPPDATA%\Programs\Dead Season,
; adds Start menu and desktop shortcuts and an uninstaller listed in Apps & features.
; Saves live in %APPDATA%\Godot\app_userdata\Dead Season and are kept on uninstall.

Unicode true
!include "MUI2.nsh"

!ifndef VERSION
  !define VERSION "0.1.0"
!endif
!define APPNAME "Dead Season"
!define UNINSTKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\DeadSeason"

Name "${APPNAME}"
OutFile "..\builds\DeadSeason-${VERSION}-setup.exe"
InstallDir "$LOCALAPPDATA\Programs\${APPNAME}"
InstallDirRegKey HKCU "Software\DeadSeason" "InstallDir"
RequestExecutionLevel user
SetCompressor /SOLID lzma
SetCompressorDictSize 64
BrandingText "${APPNAME} ${VERSION}"

VIProductVersion "${VERSION}.0"
VIAddVersionKey "ProductName" "${APPNAME}"
VIAddVersionKey "FileDescription" "${APPNAME} installer"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "ProductVersion" "${VERSION}"
VIAddVersionKey "LegalCopyright" "See CREDITS.md for third-party licenses"

!define MUI_ICON "DeadSeason.ico"
!define MUI_UNICON "DeadSeason.ico"
!define MUI_ABORTWARNING
!define MUI_FINISHPAGE_RUN "$INSTDIR\DeadSeason.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Play ${APPNAME} now"

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

Section "Install"
  SetOutPath "$INSTDIR"
  File "..\builds\windows\DeadSeason.exe"
  File "..\CREDITS.md"
  File "..\README.md"
  File "DeadSeason.ico"
  WriteUninstaller "$INSTDIR\Uninstall.exe"

  CreateDirectory "$SMPROGRAMS\${APPNAME}"
  CreateShortcut "$SMPROGRAMS\${APPNAME}\${APPNAME}.lnk" "$INSTDIR\DeadSeason.exe" "" "$INSTDIR\DeadSeason.ico"
  CreateShortcut "$SMPROGRAMS\${APPNAME}\Uninstall ${APPNAME}.lnk" "$INSTDIR\Uninstall.exe"
  CreateShortcut "$DESKTOP\${APPNAME}.lnk" "$INSTDIR\DeadSeason.exe" "" "$INSTDIR\DeadSeason.ico"

  WriteRegStr HKCU "Software\DeadSeason" "InstallDir" "$INSTDIR"
  WriteRegStr HKCU "${UNINSTKEY}" "DisplayName" "${APPNAME}"
  WriteRegStr HKCU "${UNINSTKEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNINSTKEY}" "DisplayIcon" "$INSTDIR\DeadSeason.ico"
  WriteRegStr HKCU "${UNINSTKEY}" "Publisher" "Dead Season"
  WriteRegStr HKCU "${UNINSTKEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNINSTKEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegDWORD HKCU "${UNINSTKEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINSTKEY}" "NoRepair" 1
  WriteRegDWORD HKCU "${UNINSTKEY}" "EstimatedSize" 700000
SectionEnd

Section "Uninstall"
  Delete "$INSTDIR\DeadSeason.exe"
  Delete "$INSTDIR\CREDITS.md"
  Delete "$INSTDIR\README.md"
  Delete "$INSTDIR\DeadSeason.ico"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
  Delete "$SMPROGRAMS\${APPNAME}\${APPNAME}.lnk"
  Delete "$SMPROGRAMS\${APPNAME}\Uninstall ${APPNAME}.lnk"
  RMDir "$SMPROGRAMS\${APPNAME}"
  Delete "$DESKTOP\${APPNAME}.lnk"
  DeleteRegKey HKCU "${UNINSTKEY}"
  DeleteRegKey HKCU "Software\DeadSeason"
SectionEnd
