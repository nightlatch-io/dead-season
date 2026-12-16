#!/bin/sh
# Wraps builds/windows/DeadSeason.exe into builds/DeadSeason-<version>-setup.exe.
# Uses makensis from PATH, or the NSIS unpacked in tools/.nsis (gitignored), made with:
#   mkdir -p tools/.nsis && cd tools/.nsis && apt-get download nsis nsis-common && for d in *.deb; do dpkg-deb -x $d .; done
set -e
cd "$(dirname "$0")"
V=$(python3 -c 'import json;print(json.load(open("../version.json"))["version"])')
M=makensis
if ! command -v makensis >/dev/null 2>&1; then
	N=$(cd ../tools/.nsis && pwd)
	export NSISDIR="$N/usr/share/nsis" NSISCONFDIR="$N/etc"
	M="$N/usr/bin/makensis"
fi
"$M" -V2 -DVERSION="$V" DeadSeason.nsi
ls -la ../builds/DeadSeason-"$V"-setup.exe
