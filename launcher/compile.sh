#!/usr/bin/env bash
# Compiles the launcher and both game shells into <outdir>.
#   launcher/compile.sh <debug|release> <outdir>
# FC1's shell is compiled against a stub of the game's root class name (external library,
# never included): at runtime the real class comes from the player's own game file.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODE="$1"; OUT="$2"
DEBUG=$([ "$MODE" = debug ] && echo true || echo false)
mkdir -p "$OUT" "$ROOT/build/stubs"
cd "$ROOT"
# cmd //c gets only relative paths without spaces (it splits a path like
# "C:\...\Fantastic Contraption Android\..." at the space, and Git Bash mangles quoted ones):
# compile into build/compile-out, then copy to OUT, which may be anywhere.
rm -rf build/compile-out && mkdir -p build/compile-out
cmd //c "tools\AIRSDK\bin\acompc.bat -source-path launcher/shell/stubs/fc1 -include-classes contraption.Contraption -output build/stubs/fc1-stub.swc" > /dev/null
cmd //c "tools\AIRSDK\bin\amxmlc.bat -source-path launcher/shell/src launcher/shell/launcher -debug=$DEBUG -output build/compile-out/FCLauncher.swf launcher/shell/launcher/FCLauncher.as"
# FC1Root (subclass of the game's root) is a separate code library: its base class only exists
# once the game file has loaded, so FC1Shell embeds it and loads it afterwards.
cmd //c "tools\AIRSDK\bin\acompc.bat -source-path launcher/shell/fc1hook -include-classes fcshell.fc1.FC1Root -external-library-path+=build/stubs/fc1-stub.swc -output build/stubs/fc1root.swc" > /dev/null
rm -rf build/stubs/fc1root && mkdir -p build/stubs/fc1root && unzip -q -o build/stubs/fc1root.swc library.swf -d build/stubs/fc1root
cmd //c "tools\AIRSDK\bin\amxmlc.bat -source-path launcher/shell/src launcher/shell/fc1 -debug=$DEBUG -output build/compile-out/Contraption.swf launcher/shell/fc1/FC1Shell.as"
cmd //c "tools\AIRSDK\bin\amxmlc.bat -source-path launcher/shell/src launcher/shell/fc2 -debug=$DEBUG -output build/compile-out/FantasticContraption2.swf launcher/shell/fc2/FC2Shell.as"
for f in FCLauncher.swf Contraption.swf FantasticContraption2.swf; do
  [ -f "build/compile-out/$f" ] || { echo "error: $f was not compiled" >&2; exit 1; }
  cp "build/compile-out/$f" "$OUT/"
done
