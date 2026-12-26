@echo off
rem Downloads the newest Mangatan Sync preview, if it is newer than the one
rem already here, and starts it. Uses only what Windows 10 and 11 include.
setlocal EnableExtensions DisableDelayedExpansion
title Mangatan Sync preview

set "BASE=https://github.com/Wornox/Mangatan/releases/download/preview"
set "ROOT=%LOCALAPPDATA%\MangatanPreview"
set "SYS=%SystemRoot%\System32"
if not exist "%ROOT%" mkdir "%ROOT%"

call :running
if not errorlevel 1 (
  echo The app is already running. Close it first, so two copies do not use
  echo the same library, then press a key.
  pause >nul
)

set "run="
set "sha256="
set "build="
set "pr="
echo Looking for a newer preview...
"%SYS%\curl.exe" -fsSL --retry 2 -o "%ROOT%\newest.txt" "%BASE%/windows.txt"
if errorlevel 1 goto offline
for /f "usebackq tokens=1,2 delims==" %%a in ("%ROOT%\newest.txt") do (
  if "%%a"=="run" set "run=%%b"
  if "%%a"=="sha256" set "sha256=%%b"
  if "%%a"=="build" set "build=%%b"
  if "%%a"=="pr" set "pr=%%b"
)
if not defined run goto offline
if not defined sha256 goto offline

echo Newest: build %build%, from pull request %pr%.
if exist "%ROOT%\app-%run%\mangayomi.exe" goto start

echo Downloading it (about 110 MB)...
"%SYS%\curl.exe" -fL --retry 2 --progress-bar -o "%ROOT%\preview.zip" "%BASE%/Mangatan-windows-x64.zip"
if errorlevel 1 goto failed
"%SYS%\certutil.exe" -hashfile "%ROOT%\preview.zip" SHA256 | "%SYS%\findstr.exe" /i /x "%sha256%" >nul
if errorlevel 1 (
  echo The download is damaged, or a newer preview was just published.
  goto failed
)

echo Unpacking...
if exist "%ROOT%\unpacking" rmdir /s /q "%ROOT%\unpacking"
mkdir "%ROOT%\unpacking"
"%SYS%\tar.exe" -xf "%ROOT%\preview.zip" -C "%ROOT%\unpacking"
if errorlevel 1 goto failed
if not exist "%ROOT%\unpacking\mangayomi.exe" goto failed
move "%ROOT%\unpacking" "%ROOT%\app-%run%" >nul
if errorlevel 1 goto failed
del "%ROOT%\preview.zip"

rem Older previews go, unless one is still open. The library is not in here.
call :running
if errorlevel 1 for /d %%d in ("%ROOT%\app-*") do (
  if /i not "%%~nxd"=="app-%run%" rmdir /s /q "%%d"
)

:start
>"%ROOT%\current.txt" echo %run%
echo Starting build %build%...
start "" /d "%ROOT%\app-%run%" "%ROOT%\app-%run%\mangayomi.exe"
exit /b 0

:offline
echo Could not check for a newer preview.
set "run="
if exist "%ROOT%\current.txt" set /p run=<"%ROOT%\current.txt"
if not defined run goto failed
if not exist "%ROOT%\app-%run%\mangayomi.exe" goto failed
set "build=from last time"
goto start

:failed
echo.
echo That did not work. Check the internet connection and try again.
pause
exit /b 1

rem Succeeds when the app is running.
:running
"%SYS%\tasklist.exe" /fi "imagename eq mangayomi.exe" /nh 2>nul | "%SYS%\find.exe" /i "mangayomi.exe" >nul
exit /b %errorlevel%
