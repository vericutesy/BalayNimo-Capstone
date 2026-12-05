# BalayNimo Handoff

_Last updated: Phase 2 (untested). Update this file at the end of every phase._

## Git status
Committed locally on branch `main` at `C:\dev\balaynimo`. **Not pushed.** No remote is configured; add your own with `git remote add origin <url>` and push from your own laptop.

## Current phase
**Phase 2 done in code: Firebase Auth, roles, profile, identity verification, admin review.** Phase 1 design is in `docs/PHASE1_ARCHITECTURE.md`. Next: Phase 3 (Property module).

## Untested
Nothing has been compiled or run. Flutter, Firebase CLI and Git were not installed on the machine where the code was written.
- Expect compile fixes on the first `flutter analyze` (package API drift, lints).
- `firestore.rules` and `storage.rules` were never run in the emulator or deployed.
- Not yet exercised on a device: register, login, role routing, ID upload, admin approve/reject, suspend.
- `test/validators_test.dart` has never been run.

## Set up on a new machine
Prerequisites: Git, Flutter SDK (stable), Android Studio + SDK, Node.js 18+, Firebase CLI, FlutterFire CLI.
```powershell
npm install -g firebase-tools
dart pub global activate flutterfire_cli
flutter doctor
```
Clone (use a short path, e.g. `C:\dev`):
```powershell
git clone <YOUR_PRIVATE_REPO_URL> C:\dev\balaynimo
cd C:\dev\balaynimo
```
**First time only:** the repo has no `android/` folder yet. Generate it without touching our code:
```powershell
flutter create --platforms=android --org com.balaynimo --project-name balaynimo .
git checkout -- pubspec.yaml lib/main.dart
```
Then set `minSdk = 23` in `android/app/build.gradle(.kts)` and commit the `android/` folder. On later machines, skip this step.
```powershell
flutter pub get
firebase login
flutterfire configure --project=<your-project-id> --platforms=android
firebase deploy --only firestore:rules,firestore:indexes,storage
flutter analyze
flutter test
flutter run
```
`flutterfire configure` creates `lib/firebase_options.dart` and `android/app/google-services.json`. Commit them (see below) so the next machine can skip that step.

## Files not in Git (create locally)
| File | Why | How |
|---|---|---|
| `.env` | Future secrets (PayMongo keys) | Copy `.env.example`, fill in. Not needed until Phase 9 |
| `android/local.properties` | SDK paths | Created by Flutter automatically |
| `android/key.properties` + keystore | Release signing only | Create when building a release APK; never commit |
| Service account / Admin SDK JSON | Only for scripts/emulators | Download from Firebase console when needed; never commit |

## Are `google-services.json` / `firebase_options.dart` safe to commit?
Yes for a private repo, and low risk even if leaked. They contain the Firebase project ID, app ID and a client API key. These identify the project but do not grant access; Firestore/Storage Security Rules and Auth do. They are therefore **not** in `.gitignore`. Still: keep the repo private, restrict the Android API key to your package name and SHA-1 in Google Cloud Console, and never commit service-account keys, `.env` or keystores (those are ignored). `GoogleService-Info.plist` is ignored because the app is Android-only.

## Manual one-time Firebase steps
1. Blaze plan + budget alert; enable Email/Password auth, Firestore (`asia-southeast1`), Storage.
2. First admin: register in the app, then set `users/<uid>.role = "admin"` in the Firestore console and sign in again.

## Workflow rule
After each phase: commit as `Phase N: <summary> (untested)` and update this file.

