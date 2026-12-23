# flutter_local_notifications_windows, without native code

Life_Track only shows reminders on Android, but `flutter_local_notifications`
always brings its Windows part along. Building that needs the "C++ ATL"
component of Visual Studio.

This is version 4.1.0 of that package with its native code removed, so the
Windows app builds without ATL. It uses the package's own stub. `pubspec.yaml`
points here under `dependency_overrides`.

To go back to the real package, install ATL, then delete this folder and the
override. When updating `flutter_local_notifications`, copy the matching version
here if the build complains.
