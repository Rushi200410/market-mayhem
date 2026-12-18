install manually on personal phone with usb debugging...

cd C:\Users\User\Desktop\Game\market_mayhem_phase7\packages\mm_engine

dart pub get
dart analyze
dart test


cd ..\..\app

flutter pub get
flutter analyze
flutter test


flutter devices
flutter run -d 69231VDKY0008M



how to release a new version on github 

git add .
git commit -m "Add release workflow"
git push

git tag v0.1.0
git push origin v0.1.0
