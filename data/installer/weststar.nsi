; Weststar SDL Browser Windows installer (NSIS, Modern UI 2).
; A per-user install, to %LOCALAPPDATA%\Programs\Weststar: no elevation is
; asked for, as the browser itself refuses to run elevated.
;
;   makensis -DVERSION=1.2.3 -DSRCDIR=<bundle folder> -DOUTFILE=<setup.exe> weststar.nsi
;
; SRCDIR is the folder of the Windows release zip: weststar.exe, its DLLs,
; share\weststar, etc\ssl and the licences.

Unicode true
SetCompressor /SOLID lzma

!include "MUI2.nsh"
!include "FileFunc.nsh"

!ifndef VERSION
  !error "VERSION is not defined"
!endif
!ifndef SRCDIR
  !error "SRCDIR is not defined"
!endif
!ifndef OUTFILE
  !define OUTFILE "weststar-${VERSION}-windows-x64-setup.exe"
!endif

!define APP_NAME "Weststar SDL Browser"
!define APP_KEY "Weststar"
!define APP_EXE "weststar.exe"
!define APP_PUBLISHER "Andreas Rosdal"
!define APP_URL "https://github.com/nordstjernen-web/weststar-sdl-browser"
!define APP_REGKEY "Software\Weststar"
!define APP_ARPKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\Weststar"
!define APP_SMIKEY "Software\Clients\StartMenuInternet\Weststar"
!define APP_PROGID "WeststarHTML"
!define APP_CLASSKEY "Software\Classes\${APP_PROGID}"

Name "${APP_NAME} ${VERSION}"
OutFile "${OUTFILE}"
RequestExecutionLevel user
InstallDir "$LOCALAPPDATA\Programs\Weststar"
InstallDirRegKey HKCU "${APP_REGKEY}" "InstallDir"
ShowInstDetails show
ShowUnInstDetails show
BrandingText "${APP_NAME} ${VERSION}"

VIProductVersion "${VERSION}.0"
VIAddVersionKey "ProductName" "${APP_NAME}"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "ProductVersion" "${VERSION}"
VIAddVersionKey "CompanyName" "${APP_PUBLISHER}"
VIAddVersionKey "LegalCopyright" "(c) 2026 ${APP_PUBLISHER}"
VIAddVersionKey "FileDescription" "${APP_NAME} installer"

!define MUI_ABORTWARNING
!ifdef ICON
  !define MUI_ICON "${ICON}"
!endif

!define MUI_FINISHPAGE_RUN "$INSTDIR\${APP_EXE}"
!define MUI_FINISHPAGE_RUN_TEXT "Run ${APP_NAME} now"
!define MUI_FINISHPAGE_SHOWREADME ""
!define MUI_FINISHPAGE_SHOWREADME_NOTCHECKED
!define MUI_FINISHPAGE_SHOWREADME_TEXT "Set ${APP_NAME} as my default browser"
!define MUI_FINISHPAGE_SHOWREADME_FUNCTION OpenDefaultAppsSettings
!define MUI_FINISHPAGE_LINK "Weststar on GitHub"
!define MUI_FINISHPAGE_LINK_LOCATION "${APP_URL}"

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_LICENSE "${SRCDIR}\LICENSE"
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "English"

Section "${APP_NAME} (required)" SecMain
  SectionIn RO
  SetOutPath "$INSTDIR"
  File /r "${SRCDIR}\*"

  CreateDirectory "$SMPROGRAMS\${APP_NAME}"
  CreateShortCut "$SMPROGRAMS\${APP_NAME}\${APP_NAME}.lnk" \
                 "$INSTDIR\${APP_EXE}" "" \
                 "$INSTDIR\${APP_EXE}" 0 \
                 SW_SHOWNORMAL "" "${APP_NAME}"
  CreateShortCut "$SMPROGRAMS\${APP_NAME}\Uninstall ${APP_NAME}.lnk" \
                 "$INSTDIR\uninstall.exe"

  WriteRegStr HKCU "${APP_REGKEY}" "InstallDir" "$INSTDIR"
  WriteRegStr HKCU "${APP_REGKEY}" "Version"    "${VERSION}"

  WriteRegStr   HKCU "${APP_ARPKEY}" "DisplayName"          "${APP_NAME}"
  WriteRegStr   HKCU "${APP_ARPKEY}" "DisplayVersion"       "${VERSION}"
  WriteRegStr   HKCU "${APP_ARPKEY}" "Publisher"            "${APP_PUBLISHER}"
  WriteRegStr   HKCU "${APP_ARPKEY}" "URLInfoAbout"         "${APP_URL}"
  WriteRegStr   HKCU "${APP_ARPKEY}" "DisplayIcon"          "$INSTDIR\${APP_EXE},0"
  WriteRegStr   HKCU "${APP_ARPKEY}" "InstallLocation"      "$INSTDIR"
  WriteRegStr   HKCU "${APP_ARPKEY}" "UninstallString"      '"$INSTDIR\uninstall.exe"'
  WriteRegStr   HKCU "${APP_ARPKEY}" "QuietUninstallString" '"$INSTDIR\uninstall.exe" /S'
  WriteRegDWORD HKCU "${APP_ARPKEY}" "NoModify" 1
  WriteRegDWORD HKCU "${APP_ARPKEY}" "NoRepair" 1

  ${GetSize} "$INSTDIR" "/S=0K" $0 $1 $2
  WriteRegDWORD HKCU "${APP_ARPKEY}" "EstimatedSize" "$0"

  ; Registered as a browser, so that Windows offers it under Default apps.
  WriteRegStr HKCU "${APP_SMIKEY}"                       "" "${APP_NAME}"
  WriteRegStr HKCU "${APP_SMIKEY}\DefaultIcon"           "" "$INSTDIR\${APP_EXE},0"
  WriteRegStr HKCU "${APP_SMIKEY}\shell\open\command"    "" '"$INSTDIR\${APP_EXE}"'

  WriteRegStr HKCU "${APP_SMIKEY}\Capabilities" "ApplicationName"        "${APP_NAME}"
  WriteRegStr HKCU "${APP_SMIKEY}\Capabilities" "ApplicationDescription" "A small, hand-written web browser on SDL"
  WriteRegStr HKCU "${APP_SMIKEY}\Capabilities" "ApplicationIcon"        "$INSTDIR\${APP_EXE},0"

  WriteRegStr HKCU "${APP_SMIKEY}\Capabilities\FileAssociations" ".htm"   "${APP_PROGID}"
  WriteRegStr HKCU "${APP_SMIKEY}\Capabilities\FileAssociations" ".html"  "${APP_PROGID}"
  WriteRegStr HKCU "${APP_SMIKEY}\Capabilities\FileAssociations" ".xht"   "${APP_PROGID}"
  WriteRegStr HKCU "${APP_SMIKEY}\Capabilities\FileAssociations" ".xhtml" "${APP_PROGID}"
  WriteRegStr HKCU "${APP_SMIKEY}\Capabilities\URLAssociations"  "http"   "${APP_PROGID}"
  WriteRegStr HKCU "${APP_SMIKEY}\Capabilities\URLAssociations"  "https"  "${APP_PROGID}"
  WriteRegStr HKCU "${APP_SMIKEY}\Capabilities\StartMenu" "StartMenuInternet" "${APP_KEY}"

  WriteRegStr HKCU "${APP_CLASSKEY}"                    "" "${APP_NAME} HTML Document"
  WriteRegStr HKCU "${APP_CLASSKEY}\DefaultIcon"        "" "$INSTDIR\${APP_EXE},0"
  WriteRegStr HKCU "${APP_CLASSKEY}\shell\open\command" "" '"$INSTDIR\${APP_EXE}" -- "%1"'

  WriteRegStr HKCU "Software\RegisteredApplications" "${APP_KEY}" "${APP_SMIKEY}\Capabilities"

  WriteUninstaller "$INSTDIR\uninstall.exe"
SectionEnd

Section "Desktop shortcut" SecDesktop
  CreateShortCut "$DESKTOP\${APP_NAME}.lnk" \
                 "$INSTDIR\${APP_EXE}" "" \
                 "$INSTDIR\${APP_EXE}" 0 \
                 SW_SHOWNORMAL "" "${APP_NAME}"
SectionEnd

Function OpenDefaultAppsSettings
  ExecShell "open" "ms-settings:defaultapps?registeredAppName=${APP_KEY}"
FunctionEnd

; Only what the installer put there is removed: the browser's profile
; (settings, bookmarks, history) is the user's and stays.
Section "Uninstall"
  Delete "$DESKTOP\${APP_NAME}.lnk"
  Delete "$SMPROGRAMS\${APP_NAME}\${APP_NAME}.lnk"
  Delete "$SMPROGRAMS\${APP_NAME}\Uninstall ${APP_NAME}.lnk"
  RMDir  "$SMPROGRAMS\${APP_NAME}"

  Delete "$INSTDIR\*.exe"
  Delete "$INSTDIR\*.dll"
  Delete "$INSTDIR\LICENSE"
  Delete "$INSTDIR\THIRD-PARTY-LICENSES.md"
  Delete "$INSTDIR\README.md"
  RMDir /r "$INSTDIR\share\weststar"
  RMDir    "$INSTDIR\share"
  RMDir /r "$INSTDIR\etc\ssl"
  RMDir    "$INSTDIR\etc"
  RMDir    "$INSTDIR"

  DeleteRegKey   HKCU "${APP_REGKEY}"
  DeleteRegKey   HKCU "${APP_ARPKEY}"
  DeleteRegKey   HKCU "${APP_SMIKEY}"
  DeleteRegKey   HKCU "${APP_CLASSKEY}"
  DeleteRegValue HKCU "Software\RegisteredApplications" "${APP_KEY}"
SectionEnd
