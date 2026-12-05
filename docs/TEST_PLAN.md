# BalayNimo Test Plan

Mobile-Based House Rental Finder and Landlord-Tenant Management System with Integrated 3D Panoramic Viewing.

Quality model: **ISO/IEC 25010** (product quality). This plan says what is tested, how, and what result counts as a pass. The "Result" columns are left blank on purpose: fill them in during your own test runs and attach screenshots or logs as evidence for the thesis.

> Status when this plan was written: **no test has been executed yet** (the development machine had no Flutter, Node or Firebase CLI). Every automated test in the repo was checked by hand-tracing only. Run section 2 first and fix whatever fails before the manual rounds.

## 1. Scope and environment

| Item | Value |
|---|---|
| App under test | BalayNimo Android app (Flutter), roles Tenant, Landlord, Admin |
| Backend | Firebase Auth, Firestore, Storage, Cloud Functions (Blaze), FCM |
| Payments | PayMongo **test mode** only (GCash and Maya test flows). No real money |
| Devices | 1 low-end Android (2 GB RAM, Android 8-9), 1 mid-range (Android 12-13), 1 emulator. Record models and OS versions here: ______ |
| Network | Wi-Fi, mobile data, throttled 3G, airplane mode |
| Accounts | 2 tenants, 2 landlords (one verified, one not), 1 admin. Test data only |

Out of scope: iOS, web, real payment settlement, load above 50 concurrent users, penetration testing by a third party.

## 2. Automated tests (run before every manual round)

| Layer | Command | What it covers | Files |
|---|---|---|---|
| Dart unit | `flutter test` | Pure rules: validators, geohash and distance, search/sort/filter, compare and favorites, panorama limits, matching engine, application/lease/payment/maintenance rules, predictive alert model, chat and notification helpers, reviews, analytics, moderation | 21 files in `test/` |
| Functions unit | `cd functions && npm install && npm test` | Pricing and late fees, predictive scoring, notification builders, trust score, fraud signals | 5 files in `functions/test/` |
| Security rules | `npm install && npm test` (needs Java and Firebase CLI) | Who can read or write what, in Firestore and Storage, using the local emulator | `rules_test/rules.test.js` |
| Static analysis | `flutter analyze` | Lints and type errors | whole project |
| Integration | see `integration_test/app_test.dart` | Smoke test against the local emulators; journeys listed in section 4 are still to be written | 1 file |

Pass criteria: all green, `flutter analyze` with no errors, line coverage of `lib/**/domain/**` at least 80 percent (`flutter test --coverage`, then inspect `coverage/lcov.info`).

## 3. ISO/IEC 25010 quality characteristics

| Characteristic | Sub-characteristic | How we test it | Target | Result |
|---|---|---|---|---|
| **Functional suitability** | Completeness | Walk every requirement in `docs/PHASE1_ARCHITECTURE.md` through system tests ST-01 to ST-12 | 100% of must-have features work | |
| | Correctness | Unit tests on money (centavos), late fees, match scores, trust score; compare dashboard totals with Firestore | 0 wrong amounts in 50 sample transactions | |
| | Appropriateness | Pilot tasks with real users: find a home, apply, pay, report a repair | At least 90% finish unaided | |
| **Performance efficiency** | Time behaviour | Stopwatch on mid-range device, Wi-Fi: cold start, search results, open a listing, open a 360 scene, send a chat message | Start under 4 s, search under 2 s, 360 scene under 5 s, message under 2 s | |
| | Resource use | Android Studio profiler: memory while browsing 50 listings and 3 panoramas | Under 250 MB, no growth after 5 minutes | |
| | Capacity | Seed 500 listings in the emulator; search and map | Lists stay smooth (no jank above 700 ms frames) | |
| **Compatibility** | Co-existence and interoperability | Runs alongside other apps; opens GCash/Maya checkout and returns to the app | Return to app works on 3 devices | |
| **Usability** | Learnability | First-time users complete registration and first search without help, timed | Under 5 minutes | |
| | Operability and error protection | Try wrong inputs on every form; confirm clear messages and no crash | 0 crashes, every error has a plain message | |
| | Accessibility | Text scale 200%, TalkBack on login and search, colour contrast of status chips | No clipped text, labels read aloud | |
| | User satisfaction | SUS questionnaire (10 items) with at least 15 respondents | SUS score 68 or more | |
| **Reliability** | Maturity | Run section 4 system tests 3 times | No defect at severity 1 or 2 left open | |
| | Availability and recoverability | Kill the app mid-upload and mid-payment; reopen. Airplane mode then back online | No data loss, no double charge, no stuck state | |
| | Fault tolerance | Webhook delivered twice; function retried; payment page closed early | One receipt, deterministic ids prevent duplicates | |
| **Security** | Confidentiality | Rules tests (who reads what); tenant cannot read another tenant's lease, ID photos stay private | All rules tests pass | |
| | Integrity | Client cannot write payments, trust scores, alerts, notifications; cannot approve own listing or verify self | All forbidden writes rejected | |
| | Authenticity and accountability | Sign-in required; admin actions land in `audit_logs`; webhook signature verified | 100% of admin decisions logged | |
| | Non-repudiation | Lease signing stores each party's server timestamp | Timestamps equal server time | |
| | Secrets handling | Search the repo and APK for keys (`git grep -i "sk_"`, unzip the APK) | No secret key in repo or APK | |
| **Maintainability** | Modularity, testability | Feature-first folders, pure domain rules, provider overrides | Each feature has a domain test | |
| | Analysability and modifiability | Add one new notification type and one new report reason; count files touched | At most 3 files each | |
| **Portability** | Adaptability and installability | Install the release APK on the 3 devices, upgrade over a previous build, uninstall | Installs, upgrades keep login, uninstalls cleanly | |

## 4. System tests (end-to-end, manual until automated)

Preconditions: functions, rules and indexes deployed to a **test** Firebase project; PayMongo test keys set as secrets.

| ID | Journey | Steps (short) | Expected | Result |
|---|---|---|---|---|
| ST-01 | Register and role routing | Register tenant, landlord; log out/in; admin user set in console | Each lands on their own home; tenant cannot open landlord routes | |
| ST-02 | Verification | Landlord uploads ID and selfie; admin approves, then rejects another with a reason | Status chips update; rejected user sees the reason and can resubmit | |
| ST-03 | Listing lifecycle | Verified landlord creates listing with 3+ photos, adds 360 tour, submits; admin approves | Listing is Active and Verified; edits send it back to review | |
| ST-04 | Search and match | Tenant sets preferences, searches, filters, sorts by best match, compares 3, saves one | Match badges and breakdown shown; compare blocks a 4th | |
| ST-05 | Map and 360 | Open map, near-me, pin preview, open 360 tour, follow hotspots | Location denied shows a clear message; tour loads and moves | |
| ST-06 | Apply to lease | Tenant applies, landlord proposes visit, tenant confirms, landlord approves and creates lease, both sign | Lease Active only after both signatures | |
| ST-07 | Payments | Tenant pays deposit and a rent month in PayMongo test mode; try paying twice; leave a month overdue | Receipt issued once; second attempt blocked; late fee only after grace | |
| ST-08 | Maintenance | Tenant reports an issue with a photo; landlord progresses to resolved with cost; tenant confirms or reopens | Status flow follows rules; notifications arrive | |
| ST-09 | Predictive and analytics | Landlord enables insights; file 3 similar requests; open Analytics | Alert with reasons appears; dashboard totals match payments and repairs | |
| ST-10 | Chat and notifications | Tenant messages landlord; push on a real device with functions deployed | Unread markers, bell badge and push work; tapping opens the right screen | |
| ST-11 | Reviews and trust | After 30 days (or ended lease) both rate each other; appeal one; admin hides it | Score recalculates; hidden review no longer counts | |
| ST-12 | Admin moderation | Tenant reports a listing; submit a suspicious listing; admin resolves and clears flags; open payments monitor | Audit log entries exist; stuck payments highlighted | |

## 5. Security checks (rules-focused)

Run `rules_test/rules.test.js` and also try these by hand with a second account:

1. Read another user's profile, lease, payment, conversation or notification: denied.
2. Edit your own `role`, `verificationStatus`, `trustScore` from a modified client: denied.
3. Create a payment, alert or notification document: denied.
4. Open the PayMongo webhook URL with a wrong signature: 401, no state change.
5. Upload a 20 MB file or a non-image where only images are allowed: denied by Storage rules.
6. Use a suspended account: signed out or blocked screen, no writes.

## 6. Defect log template

| ID | Found in | Severity (1 blocker, 2 major, 3 minor, 4 cosmetic) | Steps | Expected | Actual | Status |
|---|---|---|---|---|---|---|

Exit criteria for the defense build: all of section 2 green, ST-01 to ST-12 passed on at least two devices, no open severity 1 or 2 defects, SUS and timing results recorded.

## 7. Known limitations to state honestly in the thesis

- Hand-set weights (matching 25/20/15/10/10/10/10, trust score, fraud thresholds, predictive scoring) are justified by reasoning, not trained on data. Report them as such and tune with pilot data.
- Predictive maintenance has no property age or appliance age in the data model.
- Panorama viewing depends on the Pannellum script loading inside the WebView (needs internet).
- PayMongo is exercised in test mode only.
