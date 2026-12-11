@echo off
rem build.bat — gshell 构建（Windows x64）：mk 一步成包（自动编译缺失的 .tbc，
rem gui 标准库经 main.manifest 的 dep=gui static + dep_path 静态链入——G0 R4 装配结论）。
rem 与 build.sh 等价；.t 为平台无关字节码，两平台构建产物互通。
echo === gshell Build (Windows x64) ===
setlocal

if not defined TABBY_BIN set TABBY_BIN=D:\GitHub\Tabby\bin
set PROJECT_DIR=%~dp0

echo Cleaning old .tbc files...
del /q "%PROJECT_DIR%.tbc\*.tbc" 2>nul

echo Packaging...
"%TABBY_BIN%\mk.exe" "%PROJECT_DIR%main.manifest" || goto :err

echo.
echo === Build complete ===
dir /b "%PROJECT_DIR%*.t"
echo Run with: "%TABBY_BIN%\vm.exe" gshell_com.tabbyprojects.gshell_0.1.0.t [user@server]
echo Verify:   bash tools\release_check.sh
goto :eof

:err
echo === BUILD FAILED ===
exit /b 1
