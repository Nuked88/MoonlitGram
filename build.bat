@echo off
setlocal EnableExtensions

set "ROOT=%~dp0"
set "MODE=%~1"
set "VERSION=%~2"
if not defined VERSION set "VERSION=0.1.0-test"

if /I "%MODE%"=="android" goto android
if /I "%MODE%"=="android-deps" goto android_deps
if /I "%MODE%"=="android-full" goto android_full
if /I "%MODE%"=="windows" goto windows
if /I "%MODE%"=="installer" goto installer
if /I "%MODE%"=="all" goto all
if /I "%MODE%"=="prepare" goto prepare
goto usage

:android_deps
call :prepare || exit /b 1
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
call :prepare || exit /b 1
if not exist "%ROOT%android\local.properties" (
  echo Missing android\local.properties. Run: build.bat android-deps
  exit /b 1
)
pushd "%ROOT%android"
set "GIT_CONFIG_COUNT=1"
set "GIT_CONFIG_KEY_0=safe.directory"
set "GIT_CONFIG_VALUE_0=*"
call gradlew.bat :app:assembleLatestUniversalDebug --no-daemon
if errorlevel 1 (
  popd
  exit /b 1
)
if not exist "%ROOT%dist\android" mkdir "%ROOT%dist\android"
for /f "delims=" %%F in ('dir /b /a-d /o-d "app\build\outputs\apk\latestUniversal\debug\*.apk"') do (
  copy /y "app\build\outputs\apk\latestUniversal\debug\%%F" "%ROOT%dist\android\TeleFax-%VERSION%-universal-debug.apk" >nul
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%packaging\android\sign-local.ps1" -ApkPath "%ROOT%dist\android\TeleFax-%VERSION%-universal-debug.apk"
  if errorlevel 1 (
    popd
    exit /b 1
  )
  echo %ROOT%dist\android\TeleFax-%VERSION%-universal-debug.apk
  popd
  exit /b 0
)
echo APK not found.
popd
exit /b 1

:android_full
call "%~f0" android-deps "%VERSION%" || exit /b 1
call "%~f0" android "%VERSION%"
exit /b %ERRORLEVEL%

:windows
call :prepare || exit /b 1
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

:prepare
call :apply_patch android android.patch || exit /b 1
call :apply_patch desktop desktop.patch
exit /b %ERRORLEVEL%

:apply_patch
git -c safe.directory=* -C "%ROOT%%~1" apply --check "..\patches\%~2" >nul 2>&1
if not errorlevel 1 (
  echo Applying %~2...
  git -c safe.directory=* -C "%ROOT%%~1" apply "..\patches\%~2"
  exit /b %ERRORLEVEL%
)
git -c safe.directory=* -C "%ROOT%%~1" apply --reverse --check "..\patches\%~2" >nul 2>&1
if not errorlevel 1 (
  echo %~2 already applied.
  exit /b 0
)
echo Cannot apply %~2. Check local changes in %~1.
exit /b 1

:usage
echo Usage: build.bat MODE [VERSION]
echo.
echo   prepare       Apply TeleFax patches to both upstream projects.
echo   android       Build and copy the APK using existing native dependencies.
echo   android-deps  Build Android native dependencies. This is slow.
echo   android-full  Build dependencies and APK.
echo   windows       Build Telegram.exe in desktop\out\Release.
echo   installer     Build the Windows installer.
echo   all           Build APK, Windows executable, and installer.
exit /b 2
