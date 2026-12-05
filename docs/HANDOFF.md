# BalayNimo Handoff

_Last updated: Phase 3 (untested). Update this file at the end of every phase._

## Git status
Committed locally on branch `main` at `C:\dev\balaynimo`. **Not pushed.** No remote is configured; add your own with `git remote add origin <url>` and push from your own laptop.

## Current phase
**Phase 3 done in code: Property module (landlord listings, photos, admin review).** Next: Phase 4 (Search & filtering, favorites, comparison).

| Phase | Status |
|---|---|
| 1 Design | done (`docs/PHASE1_ARCHITECTURE.md`) |
| 2 Auth, roles, profile, KYC, admin user review | code written, untested |
| 3 Property module | code written, untested |

### What Phase 3 added
- `features/property/**`: entity + `PropertyRules` (readiness checks, status transitions), mapper, repository (Firestore + Storage photo upload), providers, My Listings, create/edit form, details page (owner and admin actions).
- Listing lifecycle: `draft → pending_review → active` (admin approves) or `rejected`; owners can deactivate / mark rented / reactivate (only if previously verified). Editing a reviewed listing sends it back to review.
- Admin app got a **Listings** tab (review queue).
- Only **verified landlords** can create listings; tenants only ever read `active` ones (rules enforce it).
- Rules: `properties` in `firestore.rules`, `properties/{id}/images` in `storage.rules`; new indexes in `firestore.indexes.json`.
- Tests: `test/{geohash,formatters,property_rules,property_mapper}_test.dart`, `rules_test/rules.test.js` (emulator).
- Known gap: location is typed as latitude/longitude; the map pin picker comes in Phase 5. Panorama fields exist but are filled in Phase 6. Landlord name/verified flags on a listing are copied at creation and not refreshed.

## Untested
Nothing has been compiled or run (no Flutter on the dev machine). Phases 2 and 3:
- Expect compile fixes on the first `flutter analyze`.
- Run `flutter test` (7 Dart test files) and `npm install && npm test` for the rules tests (needs Java + Firebase CLI; emulator only, no real keys).
- Manual path: landlord registers → verifies (admin approves) → creates listing with 3+ photos → submits → admin approves in Listings tab → listing shows Verified/Active; reject path shows the reason; editing an active listing returns it to review; delete works only for drafts.
- Deploy new indexes (`firebase deploy --only firestore:indexes`) or the My Listings and admin queues will fail with an index-required error.
- Phase 2 items: register, login, role routing, ID upload, admin approve/reject, suspend.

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


