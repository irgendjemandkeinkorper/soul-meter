#!/usr/bin/env bash
# Runs a benchmark script natively on Windows from WSL, with the official Godot 4.7.1 Windows
# editor build (export templates ignore --script). User data goes to a throwaway APPDATA, so the
# player's real %APPDATA%\Godot\app_userdata\SoulMeter is never touched.
#   WIN_DIR      the folder from WSL, e.g. /mnt/c/Users/<you>/AppData/Local/Temp/sm-fr904
#   WIN_DIR_WIN  the same folder as Windows sees it, e.g. C:\Users\<you>\AppData\Local\Temp\sm-fr904
# It must hold editor/Godot_v4.7.1-stable_win64_console.exe (from the godot-builds release CI uses)
# and project/ (an rsync of the worktree without .git; the .godot import cache is reused).
# Usage: run_windows.sh <log> <res:// script> [user args...]
set -u
log=$1; script=$2; shift 2
EXE=Godot_v4.7.1-stable_win64_console.exe
mkdir -p "$WIN_DIR/appdata/Godot/app_userdata/SoulMeter"
printf '[VideoSettings]\n\nScreenResolution=Vector2i(1920, 1080)\n' \
  > "$WIN_DIR/appdata/Godot/app_userdata/SoulMeter/player_config.cfg"
cd "$WIN_DIR/editor"
APPDATA="$WIN_DIR/appdata" SOUL_METER_FIXED_DICE=1 WSLENV=APPDATA/p:SOUL_METER_FIXED_DICE \
  timeout 900 "./$EXE" --path "$WIN_DIR_WIN\\project" --resolution 1920x1080 --disable-vsync \
  --script "$script" -- "$@" > "$log" 2>&1
code=$?
# timeout ends the WSL-side wrapper only; end the Windows process too.
/mnt/c/Windows/System32/taskkill.exe /IM "$EXE" /F >/dev/null 2>&1
echo "exit=$code"
