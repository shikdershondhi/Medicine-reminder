# MedTrack development guide

Technical notes for building, configuring and releasing MedTrack. For what the app does and how to install it, see the [README](README.md).

MedTrack is an Android-only Flutter app. iOS, desktop and web targets were removed on purpose.

## Tech stack

| Area | Choice |
| --- | --- |
| Framework | Flutter (CI pins 3.44.2), Material 3 |
| State | Riverpod |
| Local storage | Hive (offline-first) |
| Auth | Firebase Auth with Google sign-in, or a built-in mock user when Firebase is not configured |
| Cloud backup | Google Drive API, `drive.file` scope only |
| Notifications | `flutter_local_notifications` |
| Alarms | `alarm` (full-screen ringing alarm and vibration) |
| Prescription scan | Google ML Kit text recognition (on device) |
| Medicine suggestions | Online lookup on medex.com.bd |

## Run locally

Requirements: Flutter 3.44 or newer, JDK 17 for the Android build, and an emulator or Android device.

```bash
flutter pub get
flutter devices
flutter run -d <android-device-id>
flutter test
```

Without `google-services.json` the app starts in **offline mock mode**. It skips sign-in and uses a local mock user. Prescriptions, schedules, notifications and alarms all work. Google Drive sync does not. The published APKs are built this way.

Integration tests run on a connected Android emulator. They schedule real alarms, so use a throwaway emulator or a separate application id:

```bash
flutter test integration_test/medicine_alarm_test.dart -d <emulator-id>
```

## Project layout

```text
lib/
├── core/
│   ├── services/
│   │   ├── alarm_schedule.dart    # Pure planner: groups medicines into one alarm per minute
│   │   ├── alarm_service.dart     # Syncs the planner's result with the alarm plugin
│   │   ├── auth_service.dart      # Google sign-in, with mock fallback
│   │   ├── database_service.dart  # Hive setup, CRUD, backup export and import
│   │   ├── drive_service.dart     # Google Drive JSON backup
│   │   ├── medex_service.dart     # Medicine name lookup and cache
│   │   ├── navigation.dart        # GoRouter routes
│   │   ├── notification_service.dart
│   │   ├── ocr_service.dart       # Prescription text recognition
│   │   └── providers.dart         # Riverpod providers and notifiers
│   ├── shared/                    # Models and shared widgets
│   └── theme/                     # Light and dark themes
├── features/                      # One folder per screen group:
│   │                              # auth, dashboard, medicines, prescriptions,
│   │                              # profile, scan, settings
└── main.dart
```

## How alarms work

`planMedicineAlarms` (in `alarm_schedule.dart`) turns the stored medicines into a list of alarms, one per calendar minute, with every medicine due in that minute in a single alarm. `AlarmService.refresh()` compares that plan with the alarms already registered and adds, replaces or removes the difference. It runs on app start, after any medicine or prescription change, and when an alarm rings. The ring screen follows the plugin's live ringing state, so Stop closes it and the next dose stays scheduled.

This grouping is needed because the Android alarm plugin replaces alarms set for the same second.

## Firebase sign-in (optional)

1. Create a project in the [Firebase console](https://console.firebase.google.com/).
2. Under **Build > Authentication > Sign-in method**, enable **Google**.
3. Add an Android app with package name `com.example.medicine_reminder`, and add your debug SHA-1:
   ```bash
   keytool -list -v -alias androiddebugkey -keystore ~/.android/debug.keystore -storepass android -keypass android
   ```
4. Download `google-services.json` into `android/app/`. Do not commit it.

## Google Drive backup (optional)

1. In the Google Cloud console, pick the Firebase project and enable the **Google Drive API**.
2. Under **APIs & Services > OAuth consent screen**, choose **External** and add this scope: `https://www.googleapis.com/auth/drive.file`. It only lets the app read and write files it created itself.
3. While the app is in testing, add your account under **Test users**.

## Android permissions

Declared in [AndroidManifest.xml](android/app/src/main/AndroidManifest.xml):

| Permission | Why |
| --- | --- |
| `INTERNET` | Medicine suggestions, Firebase and Drive |
| `CAMERA` | Scanning prescriptions |
| `POST_NOTIFICATIONS` | Reminders on Android 13+ |
| `SCHEDULE_EXACT_ALARM` (up to API 32), `USE_EXACT_ALARM` | Alarms at the exact dose time |
| `RECEIVE_BOOT_COMPLETED`, `WAKE_LOCK`, `VIBRATE`, `FOREGROUND_SERVICE` | Restore alarms after a reboot and ring with the screen off |

## Releases

Releases are built by [`release.yml`](.github/workflows/release.yml) when a tag starting with `v` is pushed. It checks the tag against `version:` in `pubspec.yaml`, runs the tests, builds a signed APK and attaches it to a GitHub Release.

1. Update `version:` in `pubspec.yaml` (for example `1.1.0+2`) and raise the build number.
2. Merge to `main`, then tag and push: `git tag -a v1.1.0 -m "MedTrack 1.1.0" && git push origin v1.1.0`.

Signing uses these repository Actions secrets: `ANDROID_KEYSTORE_BASE64`, `ANDROID_STORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`. Always sign with the same key, or installed apps cannot update. Keep a private backup of the keystore.

A local release build needs `ANDROID_KEYSTORE_PATH` pointing at the keystore, plus the same password and alias variables. Debug builds need none of this.

## Project site

The page in [`docs/`](docs/) is published to GitHub Pages by [`pages.yml`](.github/workflows/pages.yml) on every push to `main` that changes `docs/`. In the repository settings, **Pages > Build and deployment** must be set to **GitHub Actions**.
