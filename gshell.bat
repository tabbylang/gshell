@echo off
rem gshell.bat — gshell 启动器（Windows；G8 部署侧固化：等宽字体钉链首 + 产物/源码自适应）
rem 用法：gshell.bat [gshell 参数…]     例：gshell.bat root@host
rem       gshell.bat selfcheck          离线自检也走它
rem 与 gshell.sh 等价：TABBY_GUI_FONT 未设时按候选清单钉等宽链首（gui 插件加载期读一次
rem env，运行期改不了；直跑 vm 会回到比例 Inter 链首 → Shell/Files 列错位，spike1 ①）。
rem 用户已设 TABBY_GUI_FONT 则尊重不覆盖。有 .t 跑产物，没有回退直跑 main.tb。
setlocal

rem 工具链：env TABBY_BIN 优先；其次脚本同级 vm.exe；再回退同级 Tabby 仓库（与 build.bat 同约定）
if not defined TABBY_BIN if exist "%~dp0vm.exe" set "TABBY_BIN=%~dp0"
if not defined TABBY_BIN if exist "%~dp0..\..\Tabby\bin\vm.exe" set "TABBY_BIN=%~dp0..\..\Tabby\bin"
if not defined TABBY_BIN set "TABBY_BIN=D:\GitHub\Tabby\bin"
if not exist "%TABBY_BIN%\vm.exe" (
    echo gshell: 找不到 vm.exe（设 TABBY_BIN 环境变量指向 Tabby bin 目录）
    exit /b 1
)

rem ① 等宽链首（用户已钉则不覆盖；候选 = docs/02 §7 Windows 清单）
if not defined TABBY_GUI_FONT if exist "%WINDIR%\Fonts\consola.ttf" set "TABBY_GUI_FONT=%WINDIR%\Fonts\consola.ttf"
if not defined TABBY_GUI_FONT if exist "%WINDIR%\Fonts\CascadiaMono.ttf" set "TABBY_GUI_FONT=%WINDIR%\Fonts\CascadiaMono.ttf"
if not defined TABBY_GUI_FONT if exist "%WINDIR%\Fonts\cournew.ttf" set "TABBY_GUI_FONT=%WINDIR%\Fonts\cournew.ttf"
if not defined TABBY_GUI_FONT echo gshell: 警告: 未找到等宽字体候选且 TABBY_GUI_FONT 未设——Shell/Files 列将错位

rem ② 产物优先，源码回退
set "PKG="
for %%f in ("%~dp0*.t") do if not defined PKG set "PKG=%%f"
if defined PKG (
    "%TABBY_BIN%\vm.exe" "%PKG%" %*
) else (
    "%TABBY_BIN%\vm.exe" "%~dp0main.tb" %*
)
endlocal
