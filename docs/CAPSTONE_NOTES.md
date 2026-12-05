# BalayNimo: Capstone Notes

Material to lift into the thesis chapters, with the honest caveats. Companion documents: `docs/PHASE1_ARCHITECTURE.md` (design), `docs/TEST_PLAN.md` (ISO 25010 testing), `docs/RELEASE_GUIDE.md` (deployment), `docs/USER_MANUAL.md`, `docs/HANDOFF.md` (what exists and what is untested).

## 1. Chapter map

| Chapter | Where the material is |
|---|---|
| 1 Introduction (problem, objectives, scope) | Rental search and management are scattered across Facebook groups, texts and paper leases; fake listings and disputes are common. Objectives map to the 16 phases below. Scope and limits in section 7 |
| 2 Review of related literature | Not written here. Compare with property portals, rental management apps, and recommender/trust systems (Bayesian averaging, rule-based fraud screening, predictive maintenance) |
| 3 Methodology | Incremental, phase-by-phase build (agile-style), Clean Architecture, ISO/IEC 25010 for evaluation. See `PHASE1_ARCHITECTURE.md` |
| 4 System design | Architecture, data model, security rules, algorithms in section 3 below |
| 5 Testing and results | `TEST_PLAN.md`; results to be filled in by you after running it |
| 6 Conclusion and recommendations | Section 7 (limitations) and section 8 (future work) |

## 2. Objectives to features

| Objective | Phase | Evidence in the app |
|---|---|---|
| Secure accounts with roles and identity verification | 2 | Email auth, Tenant/Landlord/Admin roles, ID upload and admin review, suspension |
| Trustworthy listings | 3 | Draft, review, approve lifecycle; only verified landlords publish |
| Easy discovery | 4, 5 | Search, filters, sort, compare, favorites; OpenStreetMap map, near-me |
| 3D panoramic viewing | 6 | 360 tours per room with hotspots and room links (Pannellum in a WebView) |
| Personalised matching | 7 | Weighted compatibility score with explanation and dealbreakers |
| Landlord-tenant management | 8 | Applications, visits, leases with dual signature, renewals, inspections |
| Cashless rent | 9 | PayMongo test-mode checkout (GCash/Maya), receipts, reminders, late fees |
| Maintenance workflow | 10 | Requests with photos, status flow, SLA targets, cost tracking |
| Predictive maintenance | 11 | Explainable risk scoring from repair history, opt-in alerts |
| Communication | 12 | Chat, in-app notifications, FCM push |
| Trust and reputation | 13 | Reviews, Bayesian trust score with breakdown, appeals |
| Insight for landlords | 14 | Analytics dashboard |
| Platform governance | 15 | Admin overview, reports, fraud flags, payment monitor, audit log |
| Quality assurance and deployment | 16 | Test plan, CI workflow, release guide |

## 3. Algorithms (all explainable, all in pure functions with unit tests)

### 3.1 Matching engine (`lib/features/matching/domain/matching_engine.dart`)
Weighted compatibility between a tenant's preferences and a listing: budget 25, location 20, occupants 15, pets 10, smoking 10, lease length 10, lifestyle 10 (sums to 100). Hard conflicts cap the score (pets not allowed 50, smoking 50, too many occupants 40, rent far above budget 40) and are shown as dealbreakers. **Suitability = 0.75 x compatibility + 0.25 x trust**, so a perfect-fit scam listing does not float to the top. Each criterion returns a score and a sentence, so the user sees why.

### 3.2 Trust score (`functions/src/trust.ts`)
Bayesian average of star ratings, pulled toward 3.5 with the weight of 3 imaginary reviews, so one 5-star review cannot create a perfect score. Landlord: 50% reviews, 20% repair response within SLA, 15% verification, 15% experience (capped). Tenant: 40% reviews, 40% on-time rent, 20% verification. Missing data counts as neutral (70). Output is a number 0-100 plus every component.

### 3.3 Predictive maintenance (`functions/src/predictive.ts`)
Per property and category, six factors add up to a 0-100 risk score with a sentence per factor and a suggested action: frequency in the last 12 months, repeat failures (a new report soon after the last one was marked fixed), severity of recent reports, the typical interval between reports (which also gives a predicted next date), rising repair cost, and requests still unresolved. Alerts start at medium risk. This is a transparent heuristic, not a trained model. State clearly that no property or appliance age is available.

### 3.4 Fraud signals (`functions/src/fraud.ts`)
Rule-based points: rent far below the local median (+40, or +20 if moderately low), requests for money before viewing or outside the app (+35), contact details in the description (+20), 3+ listings in 24 hours (+25), fewer than 3 photos (+10). Several different reporters in 30 days add points as well. Flag at 40, high at 70. Admins decide; nothing is blocked automatically.

### 3.5 Payments (`functions/src/pricing.ts`, mirrored in `payment.dart`)
Money in integer centavos (no floating-point errors). 3-day grace, then a flat 3% late fee per overdue month. Advance rent covers the first N months where N = advance / rent. Deterministic document ids (`{leaseId}_rent_{YYYY-MM}`) make retries and duplicate webhooks harmless.

## 4. Architecture in one paragraph

Flutter app with **Clean Architecture, feature-first** folders (domain, data, presentation per feature), **Riverpod** for state, **go_router** with role-based redirects, and Material 3. **Firestore** is the source of truth for users and roles; **Security Rules** enforce who may read or write each document and are tested in the emulator. **Cloud Functions** do what a client must not: create payments from verified webhooks, compute scores, generate notifications, raise fraud flags. **Storage** holds photos and panoramas with size and type limits. The pure-Dart domain layer has no Firebase imports, which is why most logic is unit-testable without a device.

## 5. Security design (talking points)

- Roles live in the Firestore user document; rules read it with `get()`, and users cannot change their own role, verification, trust score or status.
- The server, not the client, writes anything with money or reputation consequences: payments, trust scores, alerts, notifications, fraud flags.
- Webhook requests are authenticated with an HMAC signature before any state changes.
- Lease signatures and review timestamps must equal the server's `request.time`.
- Admin actions are append-only in `audit_logs`.
- Secrets live in Firebase Secret Manager and local git-ignored files; the repo and APK contain none.
- Known risk to mention: Firebase client config (`google-services.json`) is not secret; protection comes from rules and App Check (App Check is **not** enabled yet, see future work).

## 6. Data model summary

Collections: `users` (+ `fcm_tokens`), `documents` (KYC metadata), `properties` (+ `panorama_scenes`), `favorites`, `applications`, `leases` (+ `inspections`), `payments`, `maintenance_requests` (+ `updates`), `maintenance_alerts`, `conversations` (+ `messages`), `notifications`, `reviews`, `reports`, `fraud_flags`, `audit_logs`. Ids are deterministic wherever one-per-pair matters (application, lease, payment, conversation, alert, review, report).

## 7. Limitations (say these before the panel does)

1. The code has been written and reviewed by hand-tracing; the first compile, test run and device test were still to be done when these notes were written. Record your real results in `TEST_PLAN.md`.
2. Heuristic weights and thresholds are hand-set, not learned from data. Calibrate with pilot data and report the method.
3. Payments run in PayMongo **test mode**; no real settlement, refunds or disputes are handled.
4. Android only; English only (strings are centralised for adding Filipino later).
5. The 360 viewer loads Pannellum from a CDN, so it needs internet. Offline use needs bundling the library.
6. Analytics run on the device from the landlord's own records; very large portfolios would need server-side aggregation.
7. Not covered: legal validity of electronic lease signatures under Philippine law (check with an adviser), Data Privacy Act compliance review (you handle IDs and personal data: consent text, retention and deletion procedures need to be written), accessibility audit beyond basics.

## 8. Future work

Firebase App Check; Filipino translations; offline panorama assets; model-based predictive maintenance once enough repair data exists; escrowed deposits and refunds; owner-side tenant screening reports; iOS build; admin web dashboard; in-app dispute mediation with evidence uploads; richer charts (`fl_chart`) and CSV export.

## 9. Suggested demo script for the defense (12 minutes)

1. (1 min) Problem and architecture slide.
2. (2 min) Register landlord and tenant; admin approves the landlord's ID.
3. (2 min) Landlord publishes a listing with a 360 tour; admin approves; show the fraud hints panel.
4. (2 min) Tenant sets preferences, sees match %, opens the 360 tour, messages the landlord.
5. (2 min) Apply, approve, sign the lease on both phones.
6. (2 min) Pay the deposit with PayMongo test GCash; show the receipt and the landlord's analytics changing.
7. (1 min) Report a repair, resolve it, rate the landlord, show the trust score breakdown.

Rehearse on the demo project with seeded data and keep a screen recording as a backup in case the network fails.
