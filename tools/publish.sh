#!/bin/bash
# Push a new version from PRODUCTION (this laptop's copy) to LIVE (the public
# GitHub repo nightlatch-io/dead-season and its Releases). Testers' games pick
# it up by themselves on their next launch.
#
#   tools/publish.sh            # next version (0.2.3 -> 0.2.4), small patch if possible
#   tools/publish.sh 0.3.0      # choose the version number
#   tools/publish.sh --full     # force a full build (new executable for everyone)
#   tools/publish.sh --resume v0.3.0   # finish an upload that was cut off
#   tools/publish.sh -m "Fixed the crew picker" -m "Loot bags look like bags"
#                               # what's new (shown in the game); without -m the
#                               # commit messages since the last release are used
#
# Linux and Windows are always built, released and kept at the same version
# (the local builds/linux and builds/windows copies too). Patches reach this
# laptop's Linux copy through its own updater on the next launch.
#
# What it does:
#   1. runs the smoke test; stops if anything fails
#   2. bumps version.json, commits, tags and pushes
#   3. builds either a PATCH (only files changed since the last full build, a few MB)
#      or a FULL release (new Linux and Windows executables + Windows installer).
#      A full build is made automatically when a patch can't carry the change:
#      project settings, export settings, the updater itself, a new class_name,
#      a new Godot version, or a patch that would be large anyway.
#   4. checks the patch by running the smoke test on the last full build with it
#   5. uploads everything plus manifest.json as a new GitHub release
# Needs: godot (4.8) on PATH, gh signed in, and NSIS for the Windows installer
# (installer/build_installer.sh explains how).
set -euo pipefail
cd "$(dirname "$0")/.."
REPO=nightlatch-io/dead-season
R=builds/release            # local, gitignored: the last full build's packs and executables
mkdir -p "$R"
GODOT=${GODOT:-godot}

FORCE_FULL=0
RESUME=""
NEWV=""
NOTES_FILE=$(mktemp)
while [ $# -gt 0 ]; do
	case "$1" in
		--full) FORCE_FULL=1 ;;
		--resume) shift; RESUME="$1" ;;
		-m) shift; echo "$1" >> "$NOTES_FILE" ;;
		*) NEWV="$1" ;;
	esac
	shift
done

upload_release() {
	echo "== Uploading $TAG to live"
	# Files go up one at a time into a draft (each retried), then manifest.json,
	# and only then is the release made public, so players never see a release
	# whose files are still missing.
	FILES=()
	if [ "$KIND" = patch ]; then
		FILES+=("$OUT/patch-linux.pck" "$OUT/patch-windows.pck")
		NOTES="Update $NEWV (small patch). Games already installed update themselves on launch."
	else
		[ -f "$OUT/DeadSeason-$NEWV-setup.exe" ] && FILES+=("$OUT/DeadSeason-$NEWV-setup.exe")
		FILES+=("$OUT/DeadSeason-windows-x86_64.exe" "$OUT/DeadSeason-linux-x86_64")
		NOTES="Dead Season $NEWV. New on Windows: run DeadSeason-$NEWV-setup.exe. New on Linux: download DeadSeason-linux-x86_64, make it executable and run it. Installed games update themselves on launch."
	fi
	gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1 || gh release create "$TAG" --repo "$REPO" --draft --title "Dead Season $NEWV" --notes "$NOTES"
	for f in "${FILES[@]}" "$OUT/manifest.json"; do
		echo "   $(basename "$f") ($(( $(stat -c %s "$f") / 1048576 )) MB)"
		if [ "$(gh release view "$TAG" --repo "$REPO" --json assets -q ".assets[]|select(.name==\"$(basename "$f")\")|.size" 2>/dev/null)" = "$(stat -c %s "$f")" ] \
			&& [ "$(basename "$f")" != manifest.json ]; then
			echo "   (already uploaded)"; continue
		fi
		ok=0
		for try in 1 2 3 4; do
			if gh release upload "$TAG" --repo "$REPO" --clobber "$f"; then ok=1; break; fi
			echo "   retrying in $((try * 15)) s"; sleep $((try * 15))
		done
		[ "$ok" = 1 ] || { echo "Upload failed (network?). Finish it later with: tools/publish.sh --resume $TAG"; exit 1; }
	done
	gh release edit "$TAG" --repo "$REPO" --draft=false --latest >/dev/null
	rm -f "$OUT"/base-*.pck
	echo "== Done: $TAG is on live ($KIND)"
}

if [ -n "$RESUME" ]; then
	TAG="$RESUME"; OUT="$R/$TAG"; NEWV="${TAG#v}"
	[ -f "$OUT/manifest.json" ] || { echo "Nothing to resume in $OUT"; exit 1; }
	KIND=$( [ -f "$OUT/patch-linux.pck" ] && echo patch || echo full )
	upload_release
	exit 0
fi

[ -z "$(git status --porcelain)" ] || { echo "Commit or stash your changes first."; git status --short | head; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "Sign in first: gh auth login"; exit 1; }

OLDV=$(python3 -c 'import json;print(json.load(open("version.json"))["version"])')
OLDB=$(python3 -c 'import json;print(json.load(open("version.json"))["build"])')
if [ -z "$NEWV" ]; then NEWV=$(echo "$OLDV" | awk -F. '{print $1"."$2"."($3+1)}'); fi
NEWB=$((OLDB + 1))
TAG="v$NEWV"
echo "== Publishing $TAG (build $NEWB)"

echo "== Smoke test"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . -- --dev-test >"$R/smoke.log" 2>&1 || true
grep -q "SMOKE TEST DONE: 0 failure(s)" "$R/smoke.log" || { echo "Smoke test failed, see $R/smoke.log"; exit 1; }

# full or patch?
KIND=patch
GVER=$("$GODOT" --version)
if [ "$FORCE_FULL" = 1 ] || [ ! -f "$R/base.json" ]; then
	KIND=full
else
	BASEC=$(python3 -c 'import json;print(json.load(open("'$R'/base.json"))["commit"])')
	BASEG=$(python3 -c 'import json;print(json.load(open("'$R'/base.json"))["godot"])')
	if [ "$BASEG" != "$GVER" ] \
		|| ! git diff --quiet "$BASEC" HEAD -- project.godot export_presets.cfg scripts/autoload/updater.gd \
		|| git diff "$BASEC" HEAD -- '*.gd' | grep -q '^+class_name' \
		|| [ ! -f "$R/base-linux.pck" ] || [ ! -f "$R/base-windows.pck" ]; then
		KIND=full
		echo "   (changes need a full build)"
	fi
fi

if [ ! -s "$NOTES_FILE" ]; then
	LAST=$(git describe --tags --abbrev=0 2>/dev/null || true)
	git log --format=%s ${LAST:+$LAST..HEAD} | grep -v '^Release v' | head -8 > "$NOTES_FILE" || true
fi
python3 - "$NEWV" "$NEWB" "$NOTES_FILE" <<'EOF'
import json, sys
v, b, nf = sys.argv[1], int(sys.argv[2]), sys.argv[3]
json.dump({"version": v, "build": b}, open("version.json", "w"))
notes = [l.strip() for l in open(nf) if l.strip()] or ["Fixes and improvements"]
try:
    log = json.load(open("data/changelog.json"))
except Exception:
    log = []
log = [e for e in log if e.get("build") != b]
log.insert(0, {"version": v, "build": b, "notes": notes})
json.dump(log, open("data/changelog.json", "w"), indent=1)
EOF
rm -f "$NOTES_FILE"
git add version.json data/changelog.json
git commit -qm "Release $TAG"
git tag "$TAG"
git push -q live HEAD --tags

OUT="$R/$TAG"
rm -rf "$OUT"; mkdir -p "$OUT"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true

sha() { sha256sum "$1" | cut -d' ' -f1; }
size() { stat -c %s "$1"; }

export_full() {
	echo "== Full build"
	"$GODOT" --headless --path . --export-release "Linux" "$OUT/DeadSeason-linux-x86_64" >"$OUT/export.log" 2>&1
	"$GODOT" --headless --path . --export-release "Windows" "$OUT/DeadSeason-windows-x86_64.exe" >>"$OUT/export.log" 2>&1
	"$GODOT" --headless --path . --export-pack "Linux" "$OUT/base-linux.pck" >>"$OUT/export.log" 2>&1
	"$GODOT" --headless --path . --export-pack "Windows" "$OUT/base-windows.pck" >>"$OUT/export.log" 2>&1
	chmod +x "$OUT/DeadSeason-linux-x86_64"
	"$OUT/DeadSeason-linux-x86_64" --headless -- --dev-test >"$OUT/full-smoke.log" 2>&1 || true
	grep -q "SMOKE TEST DONE: 0 failure(s)" "$OUT/full-smoke.log" || { echo "Exported build failed its smoke test (see $OUT/full-smoke.log)"; exit 1; }
	# Linux and Windows ship together, always: refresh both local copies
	cp "$OUT/DeadSeason-windows-x86_64.exe" builds/windows/DeadSeason.exe
	mkdir -p builds/linux && cp "$OUT/DeadSeason-linux-x86_64" builds/linux/DeadSeason.x86_64 && chmod +x builds/linux/DeadSeason.x86_64
	# the local copy now runs the new executable: its old patch must not load on top
	UPD="$HOME/.local/share/godot/app_userdata/Dead Season/updates"
	if [ -d "$UPD" ]; then
		rm -f "$UPD"/patch_*.pck
		printf '{"base_build": %s, "ready_build": %s}\n' "$NEWB" "$NEWB" > "$UPD/state.json"
	fi
	if command -v makensis >/dev/null 2>&1 || [ -x tools/.nsis/usr/bin/makensis ]; then
		installer/build_installer.sh >/dev/null
		cp "builds/DeadSeason-$NEWV-setup.exe" "$OUT/"
	else
		echo "   (makensis not found: no Windows installer this time)"
	fi
	cp "$OUT/base-linux.pck" "$OUT/base-windows.pck" "$R/"
	cp "$OUT/DeadSeason-linux-x86_64" "$R/base-linux-binary"
	python3 - "$R/base.json" "$(git rev-parse HEAD)" "$NEWB" "$TAG" "$GVER" \
		"$(sha "$OUT/DeadSeason-linux-x86_64")" "$(size "$OUT/DeadSeason-linux-x86_64")" \
		"$(sha "$OUT/DeadSeason-windows-x86_64.exe")" "$(size "$OUT/DeadSeason-windows-x86_64.exe")" <<'EOF'
import json, sys
a = sys.argv
url = "https://github.com/nightlatch-io/dead-season/releases/download/%s/" % a[4]
json.dump({"commit": a[2], "build": int(a[3]), "tag": a[4], "godot": a[5],
           "full": {"linux": {"url": url + "DeadSeason-linux-x86_64", "sha256": a[6], "size": int(a[7])},
                    "windows": {"url": url + "DeadSeason-windows-x86_64.exe", "sha256": a[8], "size": int(a[9])}}},
          open(a[1], "w"), indent=1)
EOF
}

if [ "$KIND" = patch ]; then
	echo "== Patch build"
	"$GODOT" --headless --path . --export-patch "Linux" "$OUT/patch-linux.pck" --patches "$R/base-linux.pck" >"$OUT/export.log" 2>&1
	"$GODOT" --headless --path . --export-patch "Windows" "$OUT/patch-windows.pck" --patches "$R/base-windows.pck" >>"$OUT/export.log" 2>&1
	BASE_SIZE=$(size "$R/base-linux.pck")
	PS=$(size "$OUT/patch-linux.pck")
	echo "   patch is $((PS / 1048576)) MB"
	if [ "$PS" -gt $((BASE_SIZE * 4 / 10)) ]; then
		echo "   (patch is large: making a full build instead)"
		rm -f "$OUT"/patch-*.pck
		KIND=full
	else
		echo "== Checking the patch on the last full build"
		"$R/base-linux-binary" --headless -- --with-patch="$PWD/$OUT/patch-linux.pck" --dev-test >"$OUT/patch-smoke.log" 2>&1 || true
		grep -q "SMOKE TEST DONE: 0 failure(s)" "$OUT/patch-smoke.log" \
			|| { echo "The patched game failed its smoke test (see $OUT/patch-smoke.log). Try: tools/publish.sh --full"; exit 1; }
	fi
fi
[ "$KIND" = full ] && export_full

python3 - "$R/base.json" "$OUT/manifest.json" "$NEWV" "$NEWB" "$TAG" "$KIND" \
	"$( [ "$KIND" = patch ] && sha "$OUT/patch-linux.pck" || echo -)" "$( [ "$KIND" = patch ] && size "$OUT/patch-linux.pck" || echo 0)" \
	"$( [ "$KIND" = patch ] && sha "$OUT/patch-windows.pck" || echo -)" "$( [ "$KIND" = patch ] && size "$OUT/patch-windows.pck" || echo 0)" <<'EOF'
import json, sys
a = sys.argv
base = json.load(open(a[1]))
url = "https://github.com/nightlatch-io/dead-season/releases/download/%s/" % a[5]
m = {"version": a[3], "build": int(a[4]), "tag": a[5], "base_build": base["build"], "full": base["full"], "patches": {},
     "history": json.load(open("data/changelog.json"))[:10]}
if a[6] == "patch":
    m["patches"] = {"linux": {"url": url + "patch-linux.pck", "sha256": a[7], "size": int(a[8])},
                    "windows": {"url": url + "patch-windows.pck", "sha256": a[9], "size": int(a[10])}}
json.dump(m, open(a[2], "w"), indent=1)
EOF

# Linux and Windows are released together: never upload one without the other
if [ "$KIND" = patch ]; then
	for f in patch-linux.pck patch-windows.pck; do [ -s "$OUT/$f" ] || { echo "Missing $f: both platforms ship together"; exit 1; }; done
else
	for f in DeadSeason-linux-x86_64 DeadSeason-windows-x86_64.exe; do [ -s "$OUT/$f" ] || { echo "Missing $f: both platforms ship together"; exit 1; }; done
fi
upload_release
