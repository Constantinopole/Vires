# Vires

A gym log for Android, built with Flutter. Plan sessions on a calendar, tick off sets as you train, and see your progress in charts.

## What it does

- **Calendar:** plan and open sessions by day, empty or from a routine.
- **Sessions:** log sets, raise or lower the weight in one tap, and get a PR badge for a new best.
- **Timers:** a rest timer between sets, an exercise timer for holds and cardio, and a rounds timer. They also ring when the phone is locked.
- **Kettlebells:** 21 exercises and three ready routines. The reps of one-arm lifts are for each side.
- **Progress:** charts for each exercise by session, week or month, plus sessions per week.
- **Routines:** create, edit and reorder them, or share them as plain text.
- **Exercises:** a built-in library, and you can add your own.
- **App icon:** five icons to choose from in Settings.

## Keep your data safe

Everything is stored on the phone, and there is no account. In **Settings > Your data** you can:

- **Back up now** to a file, and restore it later on this phone or another one.
- Turn on **automatic backup**. Vires writes one file a day to a folder you choose and keeps the last 14. The folder is on the phone, so also keep a copy somewhere else.
- **Export for a spreadsheet**, with one line per set.

## Install and update with Obtainium

1. In Obtainium, press **Add App** and paste `https://github.com/Constantinopole/Vires`.
2. Install Vires. Obtainium then finds new versions by itself.

Versions 1.0 and 2.0 are a separate, older app. A newer version cannot replace them. To move your routines, use **Share all routines** in the old app and **Import** in the new one.

## Publish a new version

1. Open the **Actions** tab, choose **Build APK** and press **Run workflow** on `main`.
2. When it finishes, the new version is under **Releases**, and Obtainium offers it as an update.

Versions are numbered automatically: 3.0 plus the number of the build. A build of another branch is only a test. It is not published, and you can download it from the finished run.

### The signing key

Android only accepts an update that is signed with the same key as the installed app. Set this up once, before the first release:

1. Run `bash tools/make_signing_key.sh` on your own computer (Linux).
2. Follow what it prints: add `VIRES_KEY` and `VIRES_KEY_PASSWORD` to the repository's secrets, and keep a copy of the folder somewhere safe.

Without the key, builds still work, but they are not published and cannot be updated.

## Use your own timer sound

Upload a file named `timer.mp3` to the top level of this repository, next to this README, then build again. Without it, the app uses the phone's alarm sound.

## Where things are

| Path | What it holds |
| --- | --- |
| `lib/main.dart` | App start and theme |
| `lib/screens.dart` | Calendar, session, routines and exercises screens |
| `lib/progress.dart` | Progress charts |
| `lib/timer_sheet.dart` | Exercise timer |
| `lib/rounds.dart`, `lib/rounds_sheet.dart` | Rounds timer |
| `lib/alarm.dart` | Timer sound and vibration inside the app |
| `lib/phone.dart` | Files, backup folder and alarms when the phone is locked |
| `lib/backup.dart`, `lib/autobackup.dart` | Backup file, spreadsheet export and automatic backup |
| `lib/settings.dart` | Settings screen |
| `lib/share.dart` | Routine import and export as text |
| `lib/store.dart` | Saved data, exercise library and starter routines |
| `lib/models.dart` | Data types and default rest times |
| `test/` | Tests that run before every build |
| `assets/` | Pictures and sounds used inside the app |
| `android_overlay/` | Launcher icons and Android code copied into the Android project |
| `tools/android_setup.py` | Sets the app name, icons, permissions and assets during the build |
| `tools/make_signing_key.sh` | Creates the signing key on your computer |
| `.github/workflows/build-apk.yml` | The build itself |

There is no `pubspec.yaml` or `android/` folder here. The build creates both each time with `flutter create`, then copies the files above into them.
