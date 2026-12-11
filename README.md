# Contraption Launcher

Play your own Steam copy of **Fantastic Contraption Classic** (Fantastic Contraption 1 and 2) on Android, with touch controls.

The app contains **none of the games' files**. You import them from your own Steam install of Fantastic Contraption Classic on first run. Without them it can't play anything.

This is an unofficial fan project, not affiliated with or endorsed by the makers of Fantastic Contraption.

## Install

1. Download `ContraptionLauncher.apk` from the [latest release](../../releases/latest) and install it on your Android phone or tablet (allow installing from unknown sources when asked).
2. On your PC, open Steam, right-click **Fantastic Contraption Classic** > **Manage** > **Browse local files**. Copy that `Fantastic Contraption Classic` folder (or a zip of it) to your device.
3. Open the launcher and tap **Locate game folder** (or **Import game .zip**) and pick it.

Only the games' `.swf` files are required: `contraption1/Contraption.swf` and `contraption2/FantasticContraption2.swf`. Fantastic Contraption 2's music comes from the `contraption2/music/*.mp3` files: import them too if you want music. Imported files are checked against the Steam versions.

## Features

- Both games from one app, with touch gestures (pan, pinch zoom), undo/redo, snapping help and a zoom magnifier
- Settings for toolbar size and magnifier
- Export and import saves (to move them between devices or back them up)
- Fantastic Contraption 1: offline downloads of player-made levels

## Building

Needs Git Bash on Windows and:

- The [HARMAN AIR SDK](https://airsdk.harman.com/) unpacked into `tools/AIRSDK`
- A signing key at `launcher/signing/fclauncher.p12` with its password in `launcher/signing/password.txt`. Android only installs an update signed with the same key as the installed app.

Then:

```bash
bash launcher/build.sh                  # builds build/ContraptionLauncher.apk
bash launcher/test.sh fc2 fc2 --fresh   # desktop test; imports from "Game Files/" (your Steam copy)
```

Scenarios for `test.sh` are in `launcher/shell/src/fcshell/SelfTest.as`.

## Version

The version shown in the app is `versionLabel` in `launcher/app/ContraptionLauncher-android.xml`. Raise `versionNumber` there with every release too: Android uses it to accept updates.
