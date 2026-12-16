#!/bin/sh
# Wraps builds/windows/DeadSeason.exe into builds/DeadSeason-<version>-setup.exe.
# Uses makensis from PATH, or NSIS unpacked anywhere via MAKENSIS and NSISDIR.
set -e
cd "$(dirname "$0")"
V=$(sed -n 's/^const GAME_VERSION := "\(.*\)"/\1/p' ../scripts/autoload/save_system.gd)
${MAKENSIS:-makensis} -V2 -DVERSION="$V" DeadSeason.nsi
ls -la ../builds/DeadSeason-"$V"-setup.exe
