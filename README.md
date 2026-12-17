# MiniPocket

<p align="center"><img src="docs/preview.jpg" alt="
MiniPocket
 preview" width="100%"></p>

<sub>Concept preview illustration of the app.</sub>

A clean, offline money manager for Android built with Flutter.

## Features
- Income / expense / transfer transactions with categories and subcategories (e.g. Food > Lunch), notes, dates
- Optional transfer fee (saved as a separate expense)
- Bank notifications: detects BCA money in/out (Android notification access) and adds them after review or automatically
- Hide/show all amounts with an eye toggle
- Accounts (cash, bank, card, e-wallet, savings, investment) with balances
- Monthly navigation, search and filters
- Stats with pie / bar / line charts; monthly summary
- Budgets per category, recurring transactions
- Multi-currency accounts grouped by type (Cash, Bank, Investment...), per-transaction currency, editable exchange rates
- Export to Excel (.xlsx) with native charts; backup / restore
- Import a Money Manager (Realbyte) `.mmbak` backup via Settings > Restore (replaces all data)
- Currency selection; English and Indonesian; light / dark theme
- Optional PIN and biometric lock; onboarding

## Google sign-in & automatic cloud backup
Settings > Google account signs you in and keeps a backup in your private Google Drive app-data folder
(uploaded a few seconds after every change). After reinstalling, sign in again (onboarding or Settings) and choose Restore.
One-time setup (Google requires it for any app using Sign-In):
1. In Google Cloud Console create a project, enable the **Google Drive API**, and configure the OAuth consent screen
   (add yourself as a test user).
2. Create an **OAuth client ID** of type *Android* with package `com.minipocket.minipocket` (see `android/app/build.gradle*`)
   and the SHA-1 of the keystore that signs your APK (`keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android`).
3. Also create an OAuth client ID of type *Web application* (no URLs needed) and set its Client ID as defaultClientId in lib/state/cloud_state.dart (Android sign-in requires it).
4. Add scope `.../auth/drive.appdata` to the consent screen.

## Stack
Flutter, sqflite (local DB), Riverpod, fl_chart.

## Setup (Windows)
Flutter SDK is at `D:\Personal\flutter-sdk` (its `bin\internal\update_dart_sdk.ps1` was patched to skip re-downloading Dart).

```powershell
$env:Path="D:\Personal\flutter-sdk\bin;$env:Path"
$env:JAVA_HOME="C:\Program Files\Android\Android Studio\jbr"
$env:ANDROID_HOME="$env:LOCALAPPDATA\Android\Sdk"
```

## Commands
```powershell
flutter pub get
flutter run                  # on a device/emulator
flutter analyze
flutter test
flutter build apk --debug    # build\app\outputs\flutter-apk\app-debug.apk
flutter build apk --release
```
