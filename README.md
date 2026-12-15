# MiniPocket

A clean, offline money manager for Android built with Flutter.

## Features
- Income / expense / transfer transactions with categories, notes, dates
- Accounts (cash, bank, card, e-wallet, savings, investment) with balances
- Monthly navigation, search and filters
- Stats with pie / bar / line charts; monthly summary
- Budgets per category, recurring transactions
- Multi-currency accounts grouped by type (Cash, Bank, Investment...), per-transaction currency, editable exchange rates
- Export to Excel (.xlsx) with native charts; backup / restore
- Import a Money Manager (Realbyte) `.mmbak` backup via Settings > Restore (replaces all data)
- Currency selection; English and Indonesian; light / dark theme
- Optional PIN and biometric lock; onboarding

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
