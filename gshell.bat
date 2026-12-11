@echo off
rem gshell.bat - gshell launcher (Windows; G8: pin a monospace font at the chain head).
rem Usage: gshell.bat [gshell args...]     e.g. gshell.bat root@host
rem        gshell.bat selfcheck
rem Same contract as gshell.sh: when TABBY_GUI_FONT is unset, pin the first existing
rem monospace candidate. The gui plugin reads that env ONCE at load time (before any
rem program code runs); launching vm directly leaves the proportional built-in Inter
rem at the chain head and Shell/Files columns misalign (spike1). An explicitly set
rem TABBY_GUI_FONT always wins. Runs the packed .t when present, else main.tb (dev).
rem NOTE: keep this file pure ASCII - cmd parses .bat in the ANSI codepage (GBK on
rem zh-CN), UTF-8 Chinese bytes here corrupt line parsing.
setlocal

rem Toolchain: env TABBY_BIN first; then vm.exe next to this script; then the sibling
rem Tabby repo layout (same convention as build.bat).
if not defined TABBY_BIN if exist "%~dp0vm.exe" set "TABBY_BIN=%~dp0"
if not defined TABBY_BIN if exist "%~dp0..\..\Tabby\bin\vm.exe" set "TABBY_BIN=%~dp0..\..\Tabby\bin"
if not defined TABBY_BIN set "TABBY_BIN=D:\GitHub\Tabby\bin"
if not exist "%TABBY_BIN%\vm.exe" (
    echo gshell: vm.exe not found - set TABBY_BIN to the Tabby bin directory
    exit /b 1
)

rem Pin the monospace chain head (Windows candidate list, docs/02 section 7).
if not defined TABBY_GUI_FONT if exist "%WINDIR%\Fonts\consola.ttf" set "TABBY_GUI_FONT=%WINDIR%\Fonts\consola.ttf"
if not defined TABBY_GUI_FONT if exist "%WINDIR%\Fonts\CascadiaMono.ttf" set "TABBY_GUI_FONT=%WINDIR%\Fonts\CascadiaMono.ttf"
if not defined TABBY_GUI_FONT if exist "%WINDIR%\Fonts\cournew.ttf" set "TABBY_GUI_FONT=%WINDIR%\Fonts\cournew.ttf"
if not defined TABBY_GUI_FONT echo gshell: warning: no monospace candidate found and TABBY_GUI_FONT unset - Shell/Files columns will misalign

rem Packed .t first, source fallback.
set "PKG="
for %%f in ("%~dp0*.t") do if not defined PKG set "PKG=%%f"
if defined PKG (
    "%TABBY_BIN%\vm.exe" "%PKG%" %*
) else (
    "%TABBY_BIN%\vm.exe" "%~dp0main.tb" %*
)
endlocal
