# ميقات (Miqat)

An offline-first, ad-free Islamic companion app for Android and iOS.

## Features

- **Prayer times (Mecca):** calculated offline with the `adhan` package (Umm al-Qura method).
- **Adhan alarms (Android):** exact alarms via `android_alarm_manager_plus`.
- **Post-prayer reminder:** silent notification 15 minutes after each prayer. Tapping it opens the Adhkar page.
- **Quran:** offline Uthmani text with search and a last-read bookmark.
- **Tasbeeh:** counter with haptic feedback at 33 and 100.

## Setup

```bash
flutter pub get
```

1. Add `assets/data/quran_uthmani.json` (see `assets/data/README.md`).
2. Export `assets/images/logo.svg` to `logo.png` (1024x1024) and `logo_foreground.png`, then run:
   ```bash
   dart run flutter_launcher_icons
   dart run flutter_native_splash:create
   ```
3. Run: `flutter run`

## Notes

- iOS does not support `android_alarm_manager_plus`. On iOS, Adhan alarms are not scheduled yet.
- Battery exemption (`REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`) is requested on first launch. Google Play reviews this permission.
