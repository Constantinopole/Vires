# Vires

A gym log for Android, built with Flutter. Plan sessions on a calendar, tick off sets as you train, and see your progress in charts.

## What it does

- **Calendar:** plan and open sessions by day, empty or from a routine.
- **Sessions:** log sets, raise or lower the weight in one tap, and get a PR badge for a new best.
- **Timers:** a rest timer between sets, and an exercise timer for holds and cardio.
- **Progress:** charts for each exercise by session, week or month, plus sessions per week.
- **Routines:** create, edit and reorder them, or share them as plain text.
- **Exercises:** a built-in library, and you can add your own.
- **App icon:** five icons to choose from in Settings.

Everything is stored on the phone. There is no account, and the app can't export your workout history, so uninstalling it can delete that history.

## Build the APK

GitHub builds the app, so you don't need to install anything.

1. Open the **Actions** tab and choose **Build APK**.
2. Press **Run workflow**. The last build took about five minutes.
3. Open the finished run and download **Vires-apk** at the bottom of the page.
4. Unzip it and install `app-release.apk` on your phone.

## Use your own timer sound

Upload a file named `timer.mp3` to the top level of this repository, next to this README, then build again. Without it, the app uses the phone's alarm sound.

## Where things are

| Path | What it holds |
| --- | --- |
| `lib/main.dart` | App start and theme |
| `lib/screens.dart` | Calendar, session, routines and exercises screens |
| `lib/progress.dart` | Progress charts |
| `lib/timer_sheet.dart` | Exercise timer |
| `lib/alarm.dart` | Timer sound and vibration |
| `lib/settings.dart` | Icon choice and timer sound test |
| `lib/share.dart` | Routine import and export as text |
| `lib/store.dart` | Saved data, exercise library and starter routines |
| `lib/models.dart` | Data types and default rest times |
| `assets/` | Pictures and sounds used inside the app |
| `android_overlay/` | Launcher icons copied into the Android project |
| `tools/android_setup.py` | Sets the app name, icons and assets during the build |
| `.github/workflows/build-apk.yml` | The build itself |

There is no `pubspec.yaml` or `android/` folder here. The build creates both each time with `flutter create`, then copies the files above into them.
