# BalayNimo Handoff

_Last updated: Phase 16 (untested). All 16 phases are now written._ Update this file at the end of every phase._

## Git status
Committed locally on branch `main` at `C:\dev\balaynimo`. **Not pushed.** No remote is configured; add your own with `git remote add origin <url>` and push from your own laptop.

## Current phase
**Phase 16 done: testing, deployment and capstone documents. All 16 phases are written; nothing has been compiled or run yet.** Next: the first real build (see "First run checklist" below), then fill in `docs/TEST_PLAN.md` with real results.

| Phase | Status |
|---|---|
| 1 Design | done (`docs/PHASE1_ARCHITECTURE.md`) |
| 2 Auth, roles, profile, KYC, admin user review | code written, untested |
| 3 Property module | code written, untested |
| 4 Search, favorites, comparison | code written, untested |
| 5 Maps & geolocation | code written, untested |
| 6 3D panoramic viewer | code written, untested |
| 7 Matching engine | code written, untested |
| 8 Applications, visits, leases | code written, untested |
| 9 Payments | code written, untested |
| 10 Maintenance | code written, untested |
| 11 Predictive maintenance | code written, untested |
| 12 Messaging and notifications | code written, untested |
| 13 Reviews and trust scores | code written, untested |
| 14 Analytics dashboard | code written, untested |
| 15 Admin panel | code written, untested |
| 16 Testing, deployment, docs | written (nothing executed) |

### What Phase 3 added
- `features/property/**`: entity + `PropertyRules` (readiness checks, status transitions), mapper, repository (Firestore + Storage photo upload), providers, My Listings, create/edit form, details page (owner and admin actions).
- Listing lifecycle: `draft → pending_review → active` (admin approves) or `rejected`; owners can deactivate / mark rented / reactivate (only if previously verified). Editing a reviewed listing sends it back to review.
- Admin app got a **Listings** tab (review queue).
- Only **verified landlords** can create listings; tenants only ever read `active` ones (rules enforce it).
- Rules: `properties` in `firestore.rules`, `properties/{id}/images` in `storage.rules`; new indexes in `firestore.indexes.json`.
- Tests: `test/{geohash,formatters,property_rules,property_mapper}_test.dart`, `rules_test/rules.test.js` (emulator).
- Known gap: location is typed as latitude/longitude; the map pin picker comes in Phase 5. Panorama fields exist but are filled in Phase 6. Landlord name/verified flags on a listing are copied at creation and not refreshed.

### What Phase 4 added
- `features/search/**`: `PropertyFilter` + `PropertySearch` (pure Dart, client-side filtering/sorting of active listings: text, budget, type, bedrooms, occupants, lease length, move-in date, pets, smoking, furnishing, amenities, verified-only, 360-only; sort by newest/price), Explore page with search bar, filter sheet and result cards.
- `features/favorites/**`: save/unsave (`favorites/{uid}_{propertyId}` with a small property snapshot), Saved tab.
- `features/comparison/**`: pick up to 3 listings, side-by-side table (best price/area highlighted, rough move-in cost).
- Tenant home is now a bottom-nav shell (Explore / Saved / Account). New routes `/property/:id` and `/compare`. Heart and compare buttons also appear on the details page.
- `pubspec.yaml`: **flutter_riverpod pinned to ^2.6.1** (Riverpod 3 removed `valueOrNull`/`StateProvider` used by this code).
- Rules: `favorites` (tenants only, deterministic id, own data only). New indexes: `properties(status, createdAt desc)` and `favorites(userId, createdAt desc)`; deploy them or Explore/Saved will error.
- Tests: `property_search_test.dart`, `compare_favorites_test.dart`, plus favorites cases in `rules_test/rules.test.js`.
- Known gaps / decisions: filtering happens on the newest 200 active listings on the device (fine for demo scale; Phase 5 adds geohash narrowing and distance sort). Compare selection lives in memory, not Firestore, so it resets on restart. `stats.favorites` is not incremented yet (needs a Cloud Function). Phase 4 screens use inline English strings instead of `AppStrings`; move them there before any Filipino translation.
### What Phase 5 added
- `features/map/**`: OpenStreetMap (`flutter_map`) with price-pill markers; **Map tab** for tenants (shows the same filtered results as Explore, fit-to-results, my-location dot, radius circle, tap a pin for a preview card); `PlaceSearchPage` (Nominatim geocoding restricted to the Philippines: city, barangay, school, workplace, landmark); `LocationPickerPage` (landlord drops the exact pin, optional GPS, reverse-geocodes to prefill barangay/city/province/ZIP).
- Explore: **Near me** and **Search a place** chips, distance on cards, **Nearest first** sort, radius chips (1/3/5/10/25 km/any) in the filter sheet. Logic is pure Dart in `features/search/domain/property_search.dart` (`NearPoint`, `withNear`, haversine in `core/utils/geo_utils.dart`).
- Listing form: lat/lng are now read-only and set only through the map picker. Details page shows a mini map.
- New packages: `flutter_map ^7.0.2`, `latlong2`, `geolocator ^13`, `http`. No new Firestore collections, so no rules or index changes.
- Tests: `geo_utils_test`, `geocoding_test` (mock HTTP), `property_search_near_test`, compact-price cases in `formatters_test`.
- **Android setup needed** (the `android/` folder does not exist until `flutter create`): add to `android/app/src/main/AndroidManifest.xml` inside `<manifest>`:
  `<uses-permission android:name="android.permission.INTERNET"/>`,
  `<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>`,
  `<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>`.
- Known gaps: filtering is still client-side over the newest 200 active listings (no geohash range queries yet, fine at demo scale). No marker clustering. Nominatim is a free shared service (1 request/second, identifying User-Agent); OSM tiles are for light use; switch to a hosted provider before real traffic. Distance is straight-line, not travel time. Tenants' saved "preferred locations" for matching arrive with Phase 7.
- Fixed in this phase: earlier edits had corrupted a few non-ASCII characters (peso sign, degree sign, middle dots) in four Dart files and `AppStrings`; restored. Lesson: edit files with the editor tools, not PowerShell `Get-Content`/`Set-Content`.

### What Phase 6 added
- `features/panorama/**`: Pannellum 360 viewer inside `webview_flutter` (HTML in `panorama_html.dart`, JS channel `Flutter`), tenant tour page (tap red dots for info/appliance details, blue arrows to change rooms), landlord **Manage 360 tour** (upload equirectangular photo per room with 2:1 check, rename, set starting room, delete) and **hotspot editor** (tap the panorama to place Info / Appliance / Go-to-room hotspots, "Save view" stores the starting camera).
- Pure-Dart `PanoramaRules`: hotspot validation, ratio check, scene ordering, and the Pannellum config builder (drops links to deleted rooms).
- Data: `properties/{id}/panorama_scenes/{sceneId}` (hotspots stored as an array on the scene), files at `properties/{id}/panoramas/{sceneId}.jpg`; the repository keeps `hasPanorama` / `panoramaSceneCount` on the listing in sync. Deleting a room also removes links to it.
- Rules: scenes readable by signed-in users only while the listing is active (owner/admin always); only the owner writes. Panorama counters may change on a live listing without sending it back to review. Storage: 25 MB limit.
- New package: `webview_flutter ^4.10.0`. Pannellum is loaded from the jsDelivr CDN at runtime, so the tour needs internet. To go offline, bundle `pannellum.js/css` under `assets/pannellum/` (I did not download files without your say-so).
- Tests: `panorama_rules_test.dart` and three emulator cases in `rules_test/rules.test.js`.
- Not verified: the WebView JS bridge, tap-to-coordinates in edit mode, and touch behaviour on a real Android device. This is the riskiest piece of the app to run for the first time.

### What Phase 7 added
- `features/matching/domain/matching_engine.dart`: pure-Dart, explainable, rule-based `MatchingEngine`. **Compatibility** (0-100) = weighted fit: budget 25, location 20, occupants 15, pets 10, smoking 10, lease 10, lifestyle (type + amenities) 10. Criteria the tenant left blank are skipped; with no preferences the score is a neutral 50. Hard conflicts cap the score: pets 50, smoking 50, occupants 40, rent >130% of budget 40. **Suitability** = 75% compatibility + 25% trust (verified listing, verified landlord, landlord trust score when Phase 13 provides it; unverified counts 40, not 0). `matchApplicant` gives the landlord-side view for Phase 8 screening.
- Tenant **My preferences** page (Account tab): budget range, occupants, lease months, pets, smoker, property types, amenities, up to 3 preferred places (workplace/school) with radius. Saved to `users/{uid}.tenantProfile`.
- Explore cards show a "NN% match" badge, a **Best match** sort appears once preferences exist, and the listing page shows a breakdown card (per-criterion bars, warnings for deal-breakers).
- Rules: `tenantProfile` added to the user-editable keys; `trustScore` stays server-only (rules test covers both). No new indexes.
- Tests: `test/matching_engine_test.dart` (weights, caps, trust blend, applicant view, serialization, best-match sort) plus one emulator case.
- Known gaps: weights are fixed constants (document them in the thesis; tune with real feedback). Matching is computed on the device. No learning component (rule-based by design so every score can be defended).

### What Phase 8 added
- `features/applications/**`: tenant **Apply to rent** (move-in date, lease months, occupants, message; verified tenants only). A match snapshot (compatibility, suitability, deal-breakers) is frozen into the application so the landlord screens with the same numbers. Status flow `submitted -> under_review -> approved | rejected`, tenant can withdraw (and re-apply after withdrawing), landlord moves to `leased` when the lease is created. **Visit scheduling**: landlord proposes a date/time, tenant confirms or declines, landlord marks it done.
- `features/leases/**`: landlord **Create lease** from an approved application (start date, length, rent, deposit, advance, due day 1-28, editable terms template). Both parties **sign in-app** (timestamped); the lease becomes `active` when the second signature lands. **Renewal** (tenant, last 60 days) and **early termination** (either party) are requests the *other* party accepts or declines. **Move-in / move-out inspections**: checklist by area with condition, the other party acknowledges. Expired is derived from the end date (no write needed).
- Pure-Dart rules mirrored by Firestore rules: `ApplicationRules`, `LeaseRules` (add months, end date, signing, due dates, requests, validation).
- Data: `applications/{tenantId_propertyId}`, `leases/{applicationId}`, `leases/{id}/inspections/{id}`. Creating the lease and flipping the application to `leased` is one atomic batch (rules verify the lease exists with `existsAfter`).
- Account tab now has **My applications / Applications received** and **My lease / Leases** for both roles. Routes `/applications(/:id)`, `/leases(/:id)`. Listing details shows **Apply to rent** (or your application's status) for tenants.
- Rules + indexes: four new composite indexes (tenantId/landlordId + updatedAt desc on applications and leases): **deploy them**. 8 new emulator cases in `rules_test/rules.test.js`; Dart tests `application_rules_test.dart`, `lease_rules_test.dart`.
- Known gaps: no push notification yet when status changes (Phase 12). `stats.applications` on the listing is not incremented (needs a Cloud Function). The lease is an in-app agreement, not a notarized contract; no PDF export yet. Marking the listing `rented` after activation is still a manual landlord action. Inspection photos are not supported yet.

### What Phase 9 added
- **Cloud Functions (TypeScript, `functions/`, region asia-southeast1, Node 20, Blaze plan):**
  - `createCheckout` (callable): tenant-only; computes the amount **on the server** from the lease (deposit, advance, or a rent month plus late fee), creates a PayMongo **Checkout Session** (GCash and Maya), stores a `pending` payment, returns the checkout URL. Reuses a still-fresh session instead of creating duplicates. One payment doc per obligation (`{leaseId}_rent_{YYYY-MM}`, `{leaseId}_deposit`, `{leaseId}_advance`), so double payment is blocked.
  - `paymongoWebhook` (HTTPS): verifies the `Paymongo-Signature` HMAC, then in a transaction marks the payment `paid`, stores method + receipt number (`BN-YYYYMM-XXXXXX`) and notifies tenant and landlord. Idempotent.
  - `rentReminders` (daily 08:00 Manila): writes `notifications` docs 3 days before, on the due day, +1 and +7 days (landlord also told at +7). Phase 12 delivers them as push.
- App: **Payments and receipts** on a signed lease (deposit, advance, monthly schedule with Paid / Covered by advance / Due / Overdue, **Pay** opens PayMongo checkout in the browser, the page updates live when the webhook lands), receipt sheet, **Payment history / Payments received** in the Account tab, **Move-in cost estimate** card on listings.
- Rules: `payments` readable by the two parties and admin, **no client writes at all** (status cannot be forged); `notifications` owner can read, mark read, delete. Two new composite indexes on `payments`.
- Policy constants (same in `functions/src/pricing.ts` and `lib/features/payments/domain/payment.dart`): 3-day grace, then a flat 3% late fee once per overdue month; advance rent covers the first `advance / rent` months. Change both files together.
- Tests: `functions/test/pricing.test.ts` (late fee, amounts, ids, receipts, reminders, webhook signature, checkout body, event parsing), `test/payment_rules_test.dart`, 3 emulator cases.
- New Flutter packages: `cloud_functions`, `url_launcher`.
- **Setup you must do (no keys are in the repo):** create a PayMongo **test** account; `cd functions && npm install`; `firebase functions:secrets:set PAYMONGO_SECRET_KEY` (sk_test_...) and `PAYMONGO_WEBHOOK_SECRET`; copy `functions/.env.example` to `functions/.env` and set the success/cancel URLs; `firebase deploy --only functions,firestore`; in the PayMongo dashboard register a webhook for event `checkout_session.payment.paid` pointing at the deployed `paymongoWebhook` URL and use its signing secret. Android: add `<queries>` for `https` VIEW intents to the manifest if the checkout link does not open (url_launcher requirement on Android 11+).
- Known gaps: PayMongo min charge is PHP 20. Payouts to landlords are not modelled (the platform only records that the tenant paid; in test mode no real money moves). Receipts are on-screen, no PDF/BIR. No refunds or partial payments. Payment methods are GCash and Maya only (PayMongo `paymaya` = Maya). Late-fee policy is global, not per lease.

### What Phase 10 added
- `features/maintenance/**`: tenant **Report an issue** (category, priority, title, description, up to 4 photos) against a live lease; landlord sees requests on their properties. Status flow `open -> acknowledged -> scheduled -> in_progress -> resolved`, tenant then **confirms** (closed) or **reopens**; tenant can cancel before work starts. Landlord can schedule a visit date/time and enter resolution notes and an optional repair cost. Per-request **updates thread** (comments by either party). Priority drives a target resolution time (urgent 24 h, high 72 h, medium 7 d, low 14 d) and requests past target are flagged.
- Pure-Dart `MaintenanceRules` (transitions, SLA, resolution-time average, counts by category, validation) mirrored by Firestore rules. `costCentavos`, `category`, `resolvedAt` are stored on purpose: Phase 11 (predictive) and Phase 14 (analytics) read them.
- Data: `maintenance_requests/{id}` (+ `updates` subcollection), photos at `maintenance/{tenantUid}/{requestId}/{n}.jpg` (8 MB image limit). Account tab got **Maintenance** for both roles. Two new indexes (tenantId / landlordId + updatedAt desc): deploy them.
- Tests: `maintenance_rules_test.dart` + 3 emulator cases (create guards, status flow, thread).
- Known gaps: no push when status changes (Phase 12). The landlord sees photos through the stored download URL (not a Storage read rule). Photos cannot be added after creation. No vendor/contractor directory.

### What Phase 11 added
- **Engine (`functions/src/predictive.ts`, pure TypeScript, tested):** an explainable rule-based risk score per (property, category) from the repair history of the last 24 months. Points: frequency in 12 months (20/45/70/90), repeat reports within 60 days of a fix (+15 each, max 30), share of high/urgent reports (up to +15), predicted next report from the average gap (+8/15/20, ignored when the pattern has lapsed), cost jump over 50% (+10), unresolved reports (+10); capped at 100. Levels: low under 40, medium 40-69, high 70+. Every point becomes a plain-English reason shown to the landlord. This is intentionally not a trained ML model: it is defensible, needs no training data, and can be explained line by line in the thesis.
- **Functions (`functions/src/alerts.ts`):** `onMaintenanceWrite` refreshes one alert when a request changes; `onPredictiveOptIn` builds all alerts when a landlord turns the feature on (and deletes them when turned off); `predictiveRefresh` runs nightly 02:30 Manila time. Alerts are created from medium risk up; a dismissed or handled alert stays quiet until the risk rises 15+ points; high alerts also create a notification (once per month).
- **Opt-in:** `users/{uid}.settings.predictiveMaintenance` (default off). Landlord screen **Maintenance insights** (Account tab, with an active-alert badge): switch, risk cards with score bar, reasons, suggested action, **Dismiss / Mark handled / Reopen**.
- Rules: `maintenance_alerts` readable by the landlord and admin; the landlord can only change `status`; only functions create/delete. `settings` added to the user-editable keys.
- Tests: `functions/test/predictive.test.ts` (scoring cases, caps, lapsed pattern, alert decisions), `test/maintenance_alert_test.dart`, 2 emulator cases.
- Known gaps: no property age, appliance age or season in the model (the data is not collected yet). Thresholds are hand-set; with real data from the pilot they should be reviewed. Evaluation for the thesis can replay historical requests through `assess()`. Needs Cloud Functions deployed (Blaze).

### What Phase 12 added
- **Chat (`features/messaging/**`):** one thread per tenant per listing (`conversations/{tenantId_propertyId}`, messages in a subcollection). Tenants start it with **Message the landlord** on a listing; landlords can reply to anyone who applied (**Message the applicant**). Inbox with unread dots, chat screen with read markers (`lastRead.{uid}`, no counters to keep in sync). Messages cannot be edited or deleted; 1000 character limit.
- **Notifications (`features/notifications/**`):** bell with unread badge and a notifications list (tap opens the right screen, swipe to delete, mark all read) in the Account app bar for both roles, plus a **Messages** icon with an unread badge.
- **Cloud Functions (`functions/src/triggers.ts` + pure builders in `notifications.ts`):** notifications are created server-side when: an application is submitted / approved / rejected / withdrawn, a visit is proposed / confirmed / declined, a lease is created / signed / activated, a renewal or termination is requested and answered, a maintenance request is opened / progresses / is confirmed / reopened / commented on, a listing is approved or rejected, a chat message arrives (one rolling notification per thread). Ids are deterministic so trigger retries do not duplicate. `onNotificationWritten` sends the **FCM push** to the user's registered devices and removes dead tokens.
- **Push registration:** after login the app asks for permission and stores the token in `users/{uid}/fcm_tokens/{token}`; tapping a push opens `data.route`. Push is best-effort; the in-app list always works.
- Rules: `conversations` (participants only; tenant starts about an active listing, landlord only toward an applicant; updates limited to the last-message summary and your own read marker), `messages` (participants, sender = you, no edits), `users/{uid}/fcm_tokens` (owner). New indexes: conversations (participants + lastMessageAt desc), notifications (userId + createdAt desc).
- Application documents now also store `landlordName` (used for chat titles). Older applications fall back to "Landlord".
- Tests: `functions/test/notifications.test.ts`, `test/messaging_notifications_test.dart`, 5 emulator cases.
- New package: `firebase_messaging`. **Android setup:** add `<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>` to the manifest (Android 13+); FCM needs `google-services.json` as for the rest of Firebase. Deploy functions for push and server-made notifications (Blaze).
- Known gaps: no typing indicators, attachments or message search. Foreground pushes are not shown as banners (the bell updates live instead). Notifications are English only (centralised in `notifications.ts` for later translation). Notification preferences/mute are not implemented.

### What Phase 13 added
- **Reviews (`features/reviews/**`):** after a lease is signed, either side can rate the other 1-5 stars with an optional comment (`reviews/{leaseId_reviewerId}`, so one review per person per lease). Allowed once the lease is terminated/expired, has reached its end date, or has run 30 days. Reviews are immutable. Landlord reviews are public (tenants see a rating card on listings and a full list); tenant reviews are visible only to the landlord who wrote them, the tenant, and admins.
- **Appeals:** the person reviewed can appeal a review once (10-500 chars). Only an admin can resolve it or hide the review (Phase 15 adds the queue; until then an admin can edit the doc in the console: `hidden: true`, `appeal.status: upheld|dismissed`). Hidden reviews are excluded from scores.
- **Trust score (`functions/src/trust.ts` pure, `trustJobs.ts` triggers):** 0-100, explainable. Landlord = 50% reviews (Bayesian average toward 3.5 with weight 3, so one 5-star review does not make a 100) + 20% repair response (share of resolved requests fixed within the priority target) + 15% verification + 15% experience (leases, capped). Tenant = 40% reviews + 40% on-time rent (paid rent with no late fee) + 20% verification. Missing data counts as neutral 70, never zero. Written to `users/{uid}.trustScore` + `trustBreakdown` by `onReviewWritten`, `onVerificationChanged` and a nightly `trustRefresh` (02:00 Manila, users with live leases). Landlord scores are copied to their listings as `landlordTrustScore` so tenants (who cannot read user docs) get it in the match card. Clients cannot write any of these (rules).
- **My reputation** (Account tab): score, component bars and reviews about me with an Appeal button. Lease details has a **Reviews** section.
- Rules: `reviews` block (eligibility checked against the lease, parties, rating int 1-5, forged fields rejected, missing-doc reads allowed for your own id), `landlordTrustScore` protected on listings.
- Tests: `functions/test/trust.test.ts`, `test/review_rules_test.dart`, 6 emulator cases.
- Known gaps: no review edit/reply, no photo evidence on appeals, no notification when you are reviewed. Weights are hand-set and should be reviewed with pilot data. Needs functions deployed (Blaze); until then scores stay empty and the match card uses its fallback.

### What Phase 14 added
- **Landlord dashboard (`features/analytics/**`, Account tab, Analytics):** income this month and last 12 months, a 12-month income bar chart, occupancy (listings with a live lease / active + rented listings), collection rate (rent months already past due that are paid or covered by advance), overdue rent with late fees and number of tenants, leases ending within 60 days, repair stats (open, past target, average time to resolve, share fixed within target, 12-month repair cost, requests by category), listing funnel (views, saves, inquiries, applications, approved, leased, with conversion rates) and a per-listing table.
- **No new Firestore reads or rules:** the screen combines the landlord streams the app already has (`myLeasesProvider`, `myPaymentsProvider`, `myMaintenanceProvider`, `myApplicationsProvider`, `myListingsProvider`). All maths is in the pure `LandlordAnalytics.compute` / `AnalyticsRules` (reuses `PaymentRules.buildSchedule`, `MaintenanceRules`), so it matches what tenants and landlords see elsewhere. `/analytics` is landlord-only in the router.
- **Charts are hand-drawn widgets** (`BarChartCard`, progress bars), so there is no new package to install. Swap in `fl_chart` later if richer charts are wanted.
- Tests: `test/analytics_test.dart` (income windowing across year boundaries, occupancy, overdue plus late fee, collection rate, advance coverage, expiring leases, repair stats and cost window, funnel, empty states).
- Known gaps: income counts payments by the month they were paid (cash basis), not by rent period; there is no date-range picker or CSV export; view counters depend on the listing stats already kept by Phase 3-4; computed on the device, so a landlord with thousands of records would want server-side aggregates.

### What Phase 15 added
- **Admin app tabs (scrollable):** Overview, Verification, Listings, Users (these three existed), **Moderation**, **Payments**. Admin stays a role inside the same Android app (no web admin).
- **Overview (`features/moderation/presentation/admin_tabs.dart`):** a "what is waiting" banner (verifications, listings, reports, fraud flags, appeals) and platform counters (users by role, suspended, active listings, active leases, paid in the last 30 days). Read with Firestore `count()` and `sum()` aggregations, pull down to refresh.
- **Reports:** tenants can **Report this listing** (listing page) and either party can **Report a problem with this lease** (dispute). `reports/{reporterId_targetType_targetId}` so one report per person per target; reasons: scam, fake listing, harassment, inappropriate, payment dispute, other. Admins resolve or dismiss with a note; every decision writes `audit_logs`.
- **Fraud flags (`functions/src/fraud.ts` pure + `fraudJobs.ts`):** explainable rules, never automatic bans. A listing sent for review is scored: rent far below the local median (needs 3+ comparable active listings), asking for money before viewing or outside the app, phone/email/chat apps in the description, 3+ listings in 24 h, fewer than 3 photos. Three different people reporting the same listing or user in 30 days also raises a flag. Score 40+ creates `fraud_flags/{type_id}` (70+ is "high"); a cleared flag only returns if the score rises. Admin sees the signals with points and can **Clear** or **Confirm fraud** (then reject/deactivate the listing from its page, or suspend the user in Users).
- **Review appeals (completes Phase 13):** queue of open appeals; **Hide review** (upheld, review stops counting in trust scores) or **Keep review**. Rules only let an admin change `hidden` and the appeal outcome, never the rating or text.
- **Payments monitor:** latest 100 transactions with filters (all/paid/pending/failed/stuck), totals, late fees and per-method totals. "Stuck" = pending checkout older than 24 h (abandoned, or webhook missed). Read-only; clients still cannot write payments.
- Rules: `reports`, `fraud_flags`, admin-only appeal resolution on `reviews`. New index: payments (status, paidAt). Deploy indexes and functions.
- Tests: `functions/test/fraud.test.ts`, `test/moderation_test.dart`, 6 new emulator cases (plus the tightened appeal-resolution case).
- Known gaps: no automatic takedown, no user-facing report status or appeal for the reporter, no email/push to admins when a flag appears (they see the Overview banner), a report-based flag overwrites the signals of an earlier listing-based flag on the same target. Fraud thresholds are hand-set and should be tuned with pilot data. Needs functions deployed (Blaze) for flags; reports and the rest work without.

### What Phase 16 added
- `docs/TEST_PLAN.md`: ISO/IEC 25010 test plan (characteristics, measures, targets, empty result columns), 12 system tests, security checks, defect log template.
- `docs/RELEASE_GUIDE.md`: Firebase setup and deploy order (rules, indexes, secrets, functions), PayMongo test webhook, Android checklist, signing key, build commands, smoke test, rollback.
- `docs/USER_MANUAL.md`: tenant, landlord and admin guides, troubleshooting, privacy summary.
- `docs/CAPSTONE_NOTES.md`: chapter map, objectives to features, the algorithms with their weights, security talking points, limitations, future work, demo script.
- `.github/workflows/ci.yml`: analyze and unit tests, functions build and tests, rules tests on the emulator. Needs no secrets. It only runs if you host the repo on GitHub.
- `integration_test/app_test.dart`: smoke test against the local emulators (`integration_test` added to dev dependencies, auth emulator added to `firebase.json`). Full journeys are listed in the test plan, not yet automated.

### First run checklist (do this before anything else)
1. Follow "Set up on a new machine" below, then `flutter pub get`, `flutter analyze`. Expect compile errors; fix them phase by phase (the commit log is one commit per phase).
2. `flutter test`, `cd functions && npm install && npm test`, `npm install && npm test` for rules. Fix failures (the tests were only traced by hand).
3. Deploy rules and indexes to a throwaway Firebase project, then functions; run the smoke test in `docs/RELEASE_GUIDE.md` section 8.
4. Fill `docs/TEST_PLAN.md` with measured results.

## Untested
Nothing has been compiled or run (no Flutter on the dev machine). Phases 2-16:
- Phase 15 manual path: as tenant open a listing, **Report this listing**; as admin open Moderation and resolve it with a note (check `audit_logs`); submit a listing whose description says "reservation fee, text 0917 123 4567" with a very low rent and see a fraud flag (functions deployed); as landlord appeal a review, then as admin hide it and confirm the trust score recalculates; open Payments and Overview and compare the totals with the Firestore console. Run `cd functions && npm test`.
- Phase 14 manual path: as a landlord with a lease, a paid rent and a repair request, open Account, Analytics: check income tiles against the Payments received list, mark a repair resolved with a cost and watch the repair tiles change, leave a month unpaid past the grace period and see it under Overdue rent. A brand-new landlord should see zeros and dashes, not errors.
- Phase 13 manual path: with an active lease older than 30 days (set `startDate` back in the console), tenant opens the lease, **Rate your landlord**; landlord opens the lease, rates the tenant and then appeals the tenant's review; check Account, My reputation on both sides. Tenant opens the listing and sees the landlord rating card. With functions deployed, watch `users/{landlord}.trustScore` update. Run `cd functions && npm test`.
- Phase 12 manual path: tenant opens a listing and taps **Message the landlord**, sends a message; landlord sees an unread dot in Messages and a bell notification (push on a real device with deployed functions); reply and check the unread marker clears. Apply to a listing and watch the landlord notification, approve it and watch the tenant's. Run `cd functions && npm test`.
- Phase 11 manual path: as landlord turn on **Maintenance insights**; have a tenant file 3 plumbing requests on one property (resolve two quickly) and watch an alert appear with reasons within seconds (deployed functions required); dismiss it, file another and see it return only if the risk rose enough. Run `cd functions && npm test`.
- Phase 10 manual path: tenant with an active lease: Account, Maintenance, Report an issue with a photo; landlord: Acknowledge, Schedule a visit, Start work, Mark as resolved with cost; post a comment from each side; tenant confirms (or reopens). Try cancelling after work started (button gone) and reporting without an active lease (blocked).
- Phase 9 manual path (needs the setup above): with an active lease, tenant opens Lease then **Payments and receipts**, taps Pay on the deposit, completes the PayMongo **test** checkout (GCash/Maya test flow), returns: the row flips to Paid with a receipt; landlord sees it in Payments received; try paying the same item again (blocked), a month inside the lease, and watch a past-due month show Overdue with the late fee. Run `cd functions && npm test` for the pure logic.
- Phase 8 manual path: tenant (verified) opens an active listing, **Apply to rent**; landlord sees it in Applications received with the match score, proposes a visit, tenant confirms; landlord approves, **Create lease**, both sign (lease turns Active); tenant requests termination and landlord accepts; add a move-in inspection and have the other user acknowledge it. Try applying twice (blocked), unverified tenant (prompted to verify), withdrawing and re-applying.
- Phase 7 manual path: as tenant open Account, My preferences, set budget/occupants/pets and a preferred place, save; Explore should show match badges and offer Best match sort; open a listing to see the breakdown; set a budget far below the rent and confirm the warning and a low score.
- Phase 6 manual path: as landlord open a listing, **Add 360 tour**, upload a 2:1 panorama, add a second room, add an Info, an Appliance and a Go-to-room hotspot, Save view; as tenant open the active listing, **View 360 tour**, drag, tap hotspots, follow the blue arrow. Try a non-2:1 image (warning), delete a linked room (links disappear), and airplane mode (error message).
- Phase 5 manual path: as landlord create a listing and drop the pin on the map (address fields should prefill); as tenant open Map tab, allow location, tap "My location", search "Alabang", open a pin preview; on Explore tap Near me / Search a place, change the radius, switch to Nearest first; deny location permission and confirm a clear message appears.
- Expect compile fixes on the first `flutter analyze`.
- Run `flutter test` (10 Dart test files) and `npm install && npm test` for the rules tests (needs Java + Firebase CLI; emulator only, no real keys).
- Manual path: landlord registers → verifies (admin approves) → creates listing with 3+ photos → submits → admin approves in Listings tab → listing shows Verified/Active; reject path shows the reason; editing an active listing returns it to review; delete works only for drafts.
- Deploy new indexes (`firebase deploy --only firestore:indexes`) or the My Listings and admin queues will fail with an index-required error.
- Phase 4 manual path: approve a few listings, then as a tenant search by text, open filters, sort, heart a listing (appears in Saved, survives restart), add 2-3 to Compare and open the table, try adding a 4th (blocked), open a listing from Saved.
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



