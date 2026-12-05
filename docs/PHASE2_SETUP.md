# Phase 2 setup: Firebase, Auth, roles

Flutter and the Firebase CLI are **not installed** on this machine, so none of this code has been compiled or run yet. Do these steps in order.

## 1. Install tools (once)
```powershell
winget install Google.FlutterSDK   # or follow https://docs.flutter.dev/get-started/install/windows
npm install -g firebase-tools
dart pub global activate flutterfire_cli
flutter doctor
```

## 2. Create the Android shell around this code
Run from the folder that **contains** `balaynimo/` (keep the path short; Windows path limits bite Android builds):
```powershell
flutter create --platforms=android --org com.balaynimo --project-name balaynimo balaynimo
cd balaynimo
flutter pub get
```
`flutter create` keeps the existing `lib/` and `pubspec.yaml`; if it overwrote `lib/main.dart` or `pubspec.yaml`, restore ours.
In `android/app/build.gradle(.kts)` set `minSdk = 23` (Firebase requires it).

## 3. Firebase project
1. Console → create project `balaynimo` → upgrade to **Blaze** → **Billing → Budgets & alerts**: set a budget (e.g. ₱500) with email alerts at 50/90/100%.
2. Enable **Authentication → Email/Password**, **Firestore** (production mode, region `asia-southeast1`), **Storage**.
3. Link the app (generates `lib/firebase_options.dart` and `google-services.json`):
```powershell
firebase login
flutterfire configure --project=<your-project-id> --platforms=android
```
4. Deploy rules and indexes:
```powershell
firebase deploy --only firestore:rules,firestore:indexes,storage
```
5. Android: add your debug SHA-1 later when Google Sign-In/Phone auth are needed (not required for email/password).

## 4. Create the first admin
Admins cannot self-register (rules block it). Register a normal account in the app, then in Firebase Console → Firestore → `users/<uid>` change `role` to `admin`. Log out and in again.

## 5. Run and test
```powershell
flutter analyze
flutter test
flutter run
```
Manual test script: register tenant → upload ID + selfie → admin approves → tenant chip turns **Verified**; reject path shows the reason; suspend a user → they land on the blocked screen.

## What Phase 2 contains
| Area | Files |
|---|---|
| Auth (register/login/reset/logout) | `features/auth/**` |
| Role routing + guards | `core/router/app_router.dart` |
| Profile + emergency contact | `features/profile/**` |
| Identity verification (tenant: ID+selfie; landlord: +permit) | `features/verification/**` |
| Admin: verify users, suspend/reactivate | `features/admin/**` |
| Security | `firestore.rules`, `storage.rules`, `firestore.indexes.json` |
| Strings (English, centralized) | `core/l10n/app_strings.dart` |

Design notes: roles live in `users/{uid}.role` and rules read it with `get()` (no custom claims or Cloud Function needed yet). Rules prevent users from changing role/status/trust fields and from approving themselves. Riverpod providers are hand-written (no build_runner) to keep the first run simple; freezed/codegen can be adopted later.
