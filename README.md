# Fantastic Launcher

Play your own Steam copy of **Fantastic Contraption Classic** (Fantastic Contraption 1 and 2) on Android, with touch controls.

The app contains **none of the games' files**. You import them from your own Steam install of Fantastic Contraption Classic on first run. Without them it can't play anything.

This is an unofficial fan project, not affiliated with or endorsed by the makers of Fantastic Contraption.
<img width="2316" height="1080" alt="image" src="https://github.com/user-attachments/assets/0c56855d-42d5-416f-8a02-ef43aebc791b" />

<img width="2316" height="1080" alt="image" src="https://github.com/user-attachments/assets/73300ac5-2792-4ce7-991b-55cf5d1fe9f7" />


## Install

1. Download the `.apk` (for example `FantasticLauncher-v1.1.apk`) from the [latest release](../../releases/latest) and install it on your Android phone or tablet (allow installing from unknown sources when asked).
2. On your PC, open Steam, right-click **Fantastic Contraption Classic** > **Manage** > **Browse local files**. Copy that `Fantastic Contraption Classic` folder (or a zip of it) to your device.
3. Open the launcher and tap **Locate game folder** (or **Import game .zip**) and pick it.

Only the games' `.swf` files are required: `contraption1/Contraption.swf` and `contraption2/FantasticContraption2.swf`. Fantastic Contraption 2's music comes from the `contraption2/music/*.mp3` files: import them too if you want music. Imported files are checked against the Steam versions.

## Features

- Both games from one app, with touch gestures (pan, pinch zoom), undo/redo, snapping help and a zoom magnifier
- Settings for snapping, toolbar size, magnifier and full screen
- Wide phones: both games' levels fill the whole screen (more of the level, nothing stretched); menus keep their 16:9 picture, centred. Turn off **Full screen** in Settings for the original 16:9 picture
- Export and import saves (to move them between devices or back them up)
- Fantastic Contraption 1: offline downloads of player-made levels
- **Check for updates** button: downloads the latest release from this repository and opens Android's installer (Android asks once to allow installing apps from the launcher)

## Building

Needs Git Bash on Windows and:

- The [HARMAN AIR SDK](https://airsdk.harman.com/) unpacked into `tools/AIRSDK`
- A signing key at `launcher/signing/fclauncher.p12` with its password in `launcher/signing/password.txt`. Android only installs an update signed with the same key as the installed app.

Then:

```bash
bash launcher/build.sh                  # builds build/FantasticLauncher-v<version>.apk
bash launcher/test.sh fc2 fc2 --fresh   # desktop test; imports from "Game Files/" (your Steam copy)
```

Scenarios for `test.sh` are in `launcher/shell/src/fcshell/SelfTest.as`.

## Releases and versions

The version shown in the app is `versionLabel` in `launcher/app/ContraptionLauncher-android.xml`. Raise `versionNumber` there with every release too: Android uses it to accept updates.

The in-app update check reads the latest release from the GitHub API (`launcher/shell/launcher/Updater.as`). It expects a release tag like `v0.6` (compared with `versionLabel`) with the APK attached as a `.apk` asset (build.sh names it `FantasticLauncher-v<version>.apk`; any `.apk` name works), and it only works while the repository is public.

## License

The launcher's code is under the [MIT License](LICENSE). The games are not part of this project and are not covered by it.
