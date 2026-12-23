# Market Mayhem: command cheat sheet (Windows PowerShell)

## 1. One-time setup
(only if something is missing)
flutter doctor                 # everything you need should show a green tick
flutter doctor --android-licenses

## 2. Engine: install, check, test
cd C:\Users\User\Desktop\Game\market_mayhem_phase7\packages\mm_engine
dart pub get
dart analyze
dart test

## 3. App: install, check, test
cd ..\..\app
flutter pub get
flutter analyze
flutter test

## 4. Run on your phone (USB debugging)
# Phone: Settings > Developer options > USB debugging ON, plug in the cable,
# tap "Allow" on the phone's authorization pop-up (needed once).
flutter devices                # your phone must be listed
flutter run -d 69231VDKY0008M  # use the id shown by "flutter devices"
# While it runs:  r = hot reload,  R = hot restart,  q = quit

## 5. Phone shows "not authorized"
adb kill-server
adb start-server
adb devices                    # unplug/replug, tap Allow on the phone

## 6. App icon (once)
flutter pub get
dart run flutter_launcher_icons

## 7. Install a release build on the phone
flutter build apk --release
flutter install -d 69231VDKY0008M
# APK file: build\app\outputs\flutter-apk\app-release.apk

## 8. Upload to GitHub
cd C:\Users\User\Desktop\Game\market_mayhem_phase7
git add .
git commit -m "Describe your change here"
git push

## 9. Release a new version (builds Android APK + iOS file on GitHub)
git tag v0.1.1                 # bump the number each time
git push origin v0.1.1
# Then open: https://github.com/Rushi200410/market-mayhem/releases