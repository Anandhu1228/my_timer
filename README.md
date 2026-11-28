# my_timer

Offline Android countdown timer. Hours, minutes, and seconds only. No network.

The dials loop: scrolling past `00` lands on the last value, and scrolling past the last value lands on `00`.

## What it does

- Set a countdown from `00:00:00` to `23:59:59`, then start, pause, resume, stop, or restart it.
- When it reaches zero it vibrates until you tap Repeat, Stop, or Reset.
- After the main timer finishes, a rest timer can be set. Rest has Restart and Stop. Ignore hides it until the next time the main timer finishes.
- The switch at the top turns alert sound on or off. Off is vibration only. On also plays the audio file chosen with the upload icon. Main and rest can use different files. Files stay on the phone.

The countdown is tied to an end time, so it keeps counting while the app is in the background. A silent ongoing notification shows the time left.

## Build

Requires the Flutter SDK and the Android SDK.

```powershell
flutter pub get
flutter build apk --release
```

The installable file is `build\app\outputs\flutter-apk\app-release.apk`.

On some phones the system will still stop a background countdown unless the app is set to unrestricted battery use and autostart is allowed.
