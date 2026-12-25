# Smart Campus mobile app

Students and faculty report a fault, attach photos, follow repairs and accept or reopen a resolution. Maintenance staff update assigned work. Authorities review escalations and analytics. Administrators manage users, rooms and assets.

## Run the app

Complete the [backend setup](../README.md#from-a-fresh-clone-windows) first. From the repository root, run `.\start_all.ps1` and check that [API health](http://localhost:8000/health) reports both databases connected. In a second PowerShell window, run:

```powershell
Set-Location mobile
flutter pub get
flutter devices
flutter run
```

Choose an Android emulator or a connected Android phone. For the browser demo, use `flutter run -d chrome`.

| Client | API address |
|---|---|
| Android emulator | `http://10.0.2.2:8000` |
| Browser on the server computer | `http://localhost:8000` |
| Android phone on the same network | Phone URL printed by `start_all.ps1` |

On the login screen, tap the gear, enter the server address, then tap **Test** and **Save**. A saved address overrides the defaults across restarts. For a connection failure, try opening the server's `/health` URL from the device. See the [network setup](../README.md#running-on-a-physical-phone-same-wi-fi) and [demo accounts](../README.md#-demo-credentials).

## Try the workflow

1. As a student, select a building, floor and room. Describe the fault, review the NLP suggestions and submit. Record the complaint ID.
2. As the authority, assign the complaint to maintenance staff.
3. As the assigned staff member, start work, then mark the complaint resolved. A completion photo is optional.
4. As the original reporter, rate the repair and accept it to close the complaint or reject it to reopen it.

Follow the [database demo](../README.md#live-database-demo) to compare the app with MySQL and MongoDB. The notification list uses MongoDB. Device push requires [Firebase setup](../README.md#turning-on-real-fcm).

## Test and build

Run from `mobile/`:

```powershell
flutter analyze
flutter test
flutter test test/narrow_screens_test.dart
flutter build apk --debug
```

The [narrow-screen test](test/narrow_screens_test.dart) scrolls to the Recurring Faults card to check that its title fits. The debug APK is at `build/app/outputs/flutter-apk/app-debug.apk`. Look for the Smart Campus icon in the Android launcher.
