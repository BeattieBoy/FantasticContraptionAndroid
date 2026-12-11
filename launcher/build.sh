#!/usr/bin/env bash
# Builds build/ContraptionLauncher-v<versionLabel>.apk (e.g. ContraptionLauncher-v1.1.apk): the launcher for both games, containing no game files.
#   bash launcher/build.sh
# Players import their own Steam copy on first run (see GameFiles.as).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
STAGE=build/app/stage
VERSION=$(grep -oE '<versionLabel>[^<]+' launcher/app/ContraptionLauncher-android.xml | sed 's/<versionLabel>//')
[ -n "$VERSION" ] || { echo "versionLabel not found in the descriptor"; exit 1; }
APK=build/ContraptionLauncher-v$VERSION.apk
ADT=tools/AIRSDK/bin/adt.bat
CERT=launcher/signing/fclauncher.p12
PASS=launcher/signing/password.txt

[ -f "$ADT" ] || { echo "AIR SDK not found in tools/AIRSDK"; exit 1; }
[ -f "$CERT" ] || { echo "Signing key $CERT missing: Android only accepts updates signed with the same key."; exit 1; }

rm -rf "$STAGE" && mkdir -p "$STAGE/icons"
bash launcher/compile.sh release "$STAGE" | grep -iE "error" && { echo "compile failed"; exit 1; } || true
for f in FCLauncher.swf Contraption.swf FantasticContraption2.swf; do [ -f "$STAGE/$f" ] || { echo "missing $f"; exit 1; }; done
cp launcher/app/icons/*.png "$STAGE/icons/"

# Guard: nothing staged may be a game file (compare against the known Steam hashes).
GAME_HASHES=$(grep -oE 'sha: "[0-9a-f]{64}"' launcher/shell/src/fcshell/GameFiles.as | grep -oE '[0-9a-f]{64}')
while IFS= read -r f; do
  h=$(sha256sum "$f" | cut -d' ' -f1)
  if grep -q "$h" <<< "$GAME_HASHES"; then echo "REFUSING: $f is a game file"; exit 1; fi
  case "$f" in *.mp3) echo "REFUSING: $f looks like game audio"; exit 1;; esac
done < <(find "$STAGE" -type f)
echo "Staged $(find "$STAGE" -type f | wc -l) files, none from the games."

rm -f "$APK"
cmd //c "$(cygpath -w "$ADT") -package -target apk-captive-runtime -arch armv8 -storetype pkcs12 -keystore $(cygpath -w "$CERT") -storepass $(cat "$PASS") $(cygpath -w "$APK") launcher\\app\\ContraptionLauncher-android.xml -C $(cygpath -w "$STAGE") FCLauncher.swf Contraption.swf FantasticContraption2.swf icons"
echo "Built: $APK"
