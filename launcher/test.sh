#!/usr/bin/env bash
# Desktop test of the launcher app, laid out exactly like the APK (no game files in it).
#   launcher/test.sh <fc1|fc2> <scenario> [--no-compile] [--fresh]
#     --fresh  wipe the test app's storage first (game files are then re-imported)
#   TEST_W / TEST_H: window size (default 1136x640; e.g. TEST_W=1422 for a 20:9 phone)
# The player's game files are imported from "Game Files/" via the launcher's own import code.
# Scenarios: launcher/shell/src/fcshell/SelfTest.as (scenario_<name>).
# Output: build/test/out/<game>-<scenario>/result.txt + screenshots.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GAME="$1"; SCEN="$2"; shift 2
COMPILE=1; FRESH=0
for a in "$@"; do [ "$a" = "--no-compile" ] && COMPILE=0; [ "$a" = "--fresh" ] && FRESH=1; done
APPID=local.fclauncher.TestLauncher
STORE="$APPDATA/$APPID"
T="$ROOT/build/test"
mkdir -p "$T/stage"
if [ $COMPILE = 1 ]; then
  bash "$ROOT/launcher/compile.sh" debug "$T/stage" | grep -iE "error|warning" || true
fi
cat > "$T/test-app.xml" <<XML
<?xml version="1.0" encoding="utf-8" ?>
<application xmlns="http://ns.adobe.com/air/application/51.0">
	<id>$APPID</id>
	<versionNumber>0.0.1</versionNumber>
	<versionLabel>$(grep -oE '<versionLabel>[^<]*' "$ROOT/launcher/app/ContraptionLauncher-android.xml" | cut -d'>' -f2)</versionLabel>
	<filename>TestLauncher</filename>
	<supportedProfiles>extendedDesktop desktop</supportedProfiles>
	<initialWindow>
		<content>FCLauncher.swf</content>
		<renderMode>cpu</renderMode>
		<visible>true</visible>
		<width>${TEST_W:-1136}</width>
		<height>${TEST_H:-640}</height>
	</initialWindow>
</application>
XML
[ $FRESH = 1 ] && rm -rf "$STORE"
IMPORT=()
[ -f "$STORE/Local Store/games/fc1/Contraption.swf" ] && [ -f "$STORE/Local Store/games/fc2/FantasticContraption2.swf" ] || \
  IMPORT=(--import "$(cygpath -w "$ROOT/Game Files")")
OUT="$T/out/$GAME-$SCEN"
rm -rf "$OUT"
( cd "$T" && timeout 240 "$ROOT/tools/AIRSDK/bin/adl.exe" test-app.xml stage -- "${IMPORT[@]}" --game "$GAME" --selftest "$(cygpath -m "$OUT")" "$SCEN" ) > "$T/adl-$GAME-$SCEN.log" 2>&1 || true
cat "$OUT/result.txt" 2>/dev/null || { echo "no result; adl log:"; tail -30 "$T/adl-$GAME-$SCEN.log"; }
