@echo off
setlocal
if not defined GODOT_EXE set "GODOT_EXE=D:\_soft\Godot_v4.7.1-stable_mono_win64\Godot_v4.7.1-stable_mono_win64_console.exe"

if not exist "%GODOT_EXE%" (
    echo [ERROR] Godot executable not found: %GODOT_EXE%
    echo Set GODOT_EXE environment variable to your Godot 4.7+ binary.
    pause
    exit /b 1
)

cd /d "%~dp0"
if not exist artifacts mkdir artifacts
"%GODOT_EXE%" --path . --log-file artifacts\game.log %*
exit /b %errorlevel%
