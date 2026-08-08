@echo off
setlocal EnableExtensions

set "ROOT=%~dp0"
set "MODE=%~1"
set "VERSION=%~2"
if not defined VERSION set "VERSION=0.1.1"

if /I "%MODE%"=="android" goto android
if /I "%MODE%"=="android-deps" goto android_deps
if /I "%MODE%"=="android-full" goto android_full
if /I "%MODE%"=="windows" goto windows
if /I "%MODE%"=="installer" goto installer
if /I "%MODE%"=="all" goto all
goto usage

:android_deps
set "GIT_BASH=%ProgramFiles%\Git\usr\bin\bash.exe"
if not exist "%GIT_BASH%" (
  echo Git for Windows not found: %GIT_BASH%
  exit /b 1
)
pushd "%ROOT%android"
"%GIT_BASH%" scripts/build-native-windows.sh
set "RESULT=%ERRORLEVEL%"
popd
exit /b %RESULT%

:android
if not exist "%ROOT%android\local.properties" (
  echo Missing android\local.properties. Run: build.bat android-deps
  exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%packaging\android\build-release.ps1" -Version "%VERSION%"
exit /b %ERRORLEVEL%

:android_full
call "%~f0" android-deps "%VERSION%" || exit /b 1
call "%~f0" android "%VERSION%"
exit /b %ERRORLEVEL%

:windows
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%packaging\windows\build-production.ps1"
exit /b %ERRORLEVEL%

:installer
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%packaging\windows\build-installer.ps1" -Version "%VERSION%"
exit /b %ERRORLEVEL%

:all
call "%~f0" android "%VERSION%" || exit /b 1
call "%~f0" windows "%VERSION%" || exit /b 1
call "%~f0" installer "%VERSION%"
exit /b %ERRORLEVEL%

:usage
echo Usage: build.bat MODE [VERSION]
echo.
echo   android       Build and copy the APK using existing native dependencies.
echo   android-deps  Build Android native dependencies. This is slow.
echo   android-full  Build dependencies and APK.
echo   windows       Build Telegram.exe in desktop\out\Release.
echo   installer     Build the Windows installer.
echo   all           Build APK, Windows executable, and installer.
exit /b 2
