# BalayNimo — Phase 1: Architecture, Structure, Schema, ERD, Roadmap

Derived from the Chapter 1–3 manuscript (10 modules, GCash/Maya payments, optional Predictive AI Maintenance, trust scores, Muntinlupa pilot but location-agnostic).

---

## 1. Software Architecture

### 1.1 Architectural decisions

| Concern | Decision | Why |
|---|---|---|
| Client | Flutter 3.x, Android only; Admin is a role inside the same mobile app | One codebase, three role experiences |
| Pattern | Clean Architecture, feature-first: `presentation → domain ← data` | Testable domain, swappable backends |
| State | Riverpod (`flutter_riverpod` + `riverpod_annotation` codegen) | Compile-safe DI + state |
| Navigation | `go_router` with role-based redirect guards | Declarative, deep links, shell routes per role |
| Models | `freezed` + `json_serializable` for entities/DTOs | Immutable, equality, copyWith |
| Errors | `Either<Failure, T>` via `fpdart` in repositories | No thrown exceptions crossing layers |
| Auth | Firebase Authentication (email/password, optional Google), custom claim `role` | Role enforced in Security Rules |
| Database | Cloud Firestore | Realtime, offline cache |
| Push | Firebase Cloud Messaging, sent from Cloud Functions | Server-side triggers |
| Files | Firebase Storage (paths: `properties/{id}/images`, `properties/{id}/panoramas`, `kyc/{uid}`, `leases/{id}`, `receipts/{id}`, `maintenance/{id}`, `chat/{cid}`), protected by Storage Security Rules | Decided in review: removes the Supabase token bridge |
| Maps | `flutter_map` + OpenStreetMap tiles, Nominatim geocoding | No API key/billing |
| 360° viewer | Pannellum inside `webview_flutter`, bundled HTML asset, hotspots JSON injected via JS channel | Per your spec |
| Backend logic | Firebase Cloud Functions (TypeScript, Blaze plan) | FCM, payment webhooks, receipts, trust recompute, predictive maintenance |
| Payments | PayMongo (GCash + Maya) in **test mode** via Cloud Functions + webhook | Manuscript limits to sandbox; secrets never in app |

### 1.2 Decisions confirmed (review)

Blaze plan (set a billing budget alert); PayMongo test mode for GCash/Maya; Admin is a role in the mobile app; Android only; English only with all strings centralized (core/l10n/app_strings.dart) so Filipino can be added later; files in Firebase Storage (single auth system, no token bridge). Listings keep exact-location input (map pin + address) and map view.

### 1.3 Layered view

```
┌──────────────────────────── Flutter App ────────────────────────────┐
│ Presentation  Pages · Widgets · Riverpod Notifiers/Providers        │
│      │ calls                                                         │
│ Domain        Entities · Repository interfaces · UseCases            │
│      │ (pure Dart; includes MatchingEngine, TrustScoreCalculator)    │
│ Data          Repository impls · Datasources (Firestore, Storage,    │
│               FCM, Nominatim, Functions) · DTO/Mappers               │
└──────┬───────────────┬──────────────┬───────────────┬───────────────┘
       ▼               ▼              ▼               ▼
  Firebase Auth   Cloud Firestore  Firebase Storage Cloud Functions
                       ▲                                  │
                       └──── triggers: FCM push, payment webhook,
                             receipts, trust score, predictive maintenance
```

### 1.4 Where each AI feature runs

* **Tenant–Property Matching**: pure-Dart `MatchingEngine` in `domain/` (weighted multi-criteria scoring, explainable). Runs on-device for live results; the score is snapshotted into `applications` on submit so landlords see it. Weights (initial): budget 25, location/distance 20, occupants vs capacity 15, pets 10, smoking 10, lease duration 10, trust/verification 10. Hard-fail rules (pets/smoking forbidden → capped score) are explicit. **Compatibility %** = weighted preference fit; **Suitability score** = compatibility blended with trust/payment reliability/verification.
* **Predictive Maintenance**: Cloud Function (scheduled daily + on `maintenance_requests` create) computes per-property risk from category frequency, recurrence within 30/90/180 days, repair time, property age. Writes `maintenance_alerts` with `riskScore` (0–100), `alertLevel` (low/medium/high/critical), `suggestedActions`. Opt-in per landlord (`users.settings.predictiveMaintenanceEnabled`); landlord reviews/dismisses (manuscript: AI never acts on its own).
* Both engines are deterministic and rule-based so they are defensible in the capstone defense (no black box); the interface allows swapping in an ML model later.

### 1.5 Security model (summary; rules written in Phase 2)

* Role in Firebase custom claim: `tenant | landlord | admin`. `users/{uid}.verificationStatus` gates listing creation and applications.
* Firestore Rules: owner-only reads for private data; participant-only access to messages/leases/payments; admin full read; clients can **not** write `payments.status`, `trust_scores`, `maintenance_alerts` (Functions only).
* Documents with PII (IDs) live in Firebase Storage under rule-protected paths (owner + admin only); Firestore stores only the path.

---

## 2. Flutter Folder Structure

Feature-first Clean Architecture. Each feature has `data/`, `domain/`, `presentation/`.

```
balaynimo/
├── pubspec.yaml
├── analysis_options.yaml
├── firebase.json / firestore.rules / firestore.indexes.json
├── assets/
│   ├── pannellum/ (pannellum.htm, pannellum.js, pannellum.css, viewer.html)
│   ├── images/ · icons/ · fonts/
├── functions/                     # Cloud Functions (TypeScript)
│   └── src/ (index.ts, notifications/, payments/, maintenance/, trust/, auth/)
├── storage.rules
├── docs/
├── test/ · integration_test/
└── lib/
    ├── main.dart · main_dev.dart · main_prod.dart · app.dart
    ├── bootstrap.dart             # Firebase init, ProviderScope
    ├── firebase_options.dart
    ├── core/
    │   ├── config/        (env.dart, app_constants.dart, feature_flags.dart)
    │   ├── theme/         (app_theme.dart, color_schemes.dart, typography.dart)
    │   ├── router/        (app_router.dart, route_names.dart, role_guard.dart)
    │   ├── error/         (failure.dart, exceptions.dart)
    │   ├── utils/         (result.dart, validators.dart, formatters.dart, debouncer.dart, geo_utils.dart)
    │   ├── services/      (fcm_service.dart, location_service.dart, storage_service.dart, geocoding_service.dart)
    │   ├── network/       (functions_client.dart)
    │   └── widgets/       (app_button, app_text_field, property_card, empty_state, shimmer, rating_stars, status_chip ...)
    ├── shared/
    │   ├── domain/ (entities: app_user, geo_point_vo, money; enums)
    │   └── providers/ (firebase_providers.dart, current_user_provider.dart)
    └── features/
        ├── auth/                  # register, login, role selection, session
        ├── verification/          # tenant ID, landlord & property docs
        ├── profile/               # edit profile, preferences, emergency contact
        ├── property/              # listings CRUD, images, details, verified badge
        ├── search/                # search, advanced filters, nearby, manual location
        ├── favorites/
        ├── comparison/
        ├── map/                   # flutter_map, clusters, nearby
        ├── panorama/              # Pannellum viewer, hotspot editor, scene manager
        ├── matching/              # MatchingEngine, compatibility/suitability
        ├── applications/          # apply, screening, approve/reject, status
        ├── visits/                # schedule/reschedule/cancel
        ├── leases/                # digital lease, renewal, termination, inspections
        ├── payments/              # pay (GCash/Maya), history, receipts, move-in estimator
        ├── maintenance/           # requests, tracking, scheduling, history
        ├── predictive_maintenance/# alerts, review/dismiss, risk dashboard
        ├── messaging/             # conversations, chat
        ├── notifications/         # in-app list + FCM handling
        ├── reviews_trust/         # ratings, trust score, appeals
        ├── analytics/             # occupancy, income, listing performance, price insights
        ├── documents/             # document center
        └── admin/                 # verify users/properties, reports, fraud, disputes, transactions, analytics
```

Per-feature template (example `property`):

```
features/property/
├── data/
│   ├── datasources/property_remote_datasource.dart
│   ├── models/property_model.dart            # freezed + fromFirestore/toFirestore
│   └── repositories/property_repository_impl.dart
├── domain/
│   ├── entities/property.dart
│   ├── repositories/property_repository.dart # abstract
│   └── usecases/ (create_property, update_property, watch_listings, ...)
└── presentation/
    ├── providers/property_providers.dart
    ├── pages/ (property_details_page, my_listings_page, create_listing_page)
    └── widgets/
```

Dependency rule: `presentation → domain ← data`; features talk to each other only through domain interfaces/providers, never data classes.

Role shells: `TenantShell` (Home/Search, Map, Favorites, Messages, Profile), `LandlordShell` (Dashboard, Listings, Applications, Messages, Profile), `AdminShell` (mobile bottom-nav/drawer).

---

## 3. Firestore Database Schema

Conventions: doc IDs auto-generated unless noted; every doc has `createdAt`, `updatedAt` (server timestamps); money as integer **centavos** (`amountCentavos`) to avoid float error; enums stored as lowercase strings; denormalized fields marked ⓓ to avoid joins; geo via `geohash` (`geoflutterfire_plus`) + `lat/lng`.

### 3.1 `users/{uid}`
```
role: tenant|landlord|admin            email, phoneNumber, displayName, photoUrl
firstName, lastName, birthDate, gender
address: {city, barangay, province}
emergencyContact: {name, relationship, phone}
verificationStatus: unverified|pending|verified|rejected
verificationRejectReason?
accountStatus: active|suspended|banned
fcmTokens: [string]
settings: {predictiveMaintenanceEnabled: bool, notificationPrefs: {...}}
tenantProfile?: {                       # drives matching
  budgetMin, budgetMax (centavos), occupants, hasPets, petTypes[], smoker,
  preferredLeaseMonths, preferredLocations: [{label, lat, lng, geohash, radiusKm}],
  propertyTypes[], lifestyleTags[]      # e.g. quiet, near_school, wfh
}
landlordProfile?: {businessName?, propertiesCount ⓓ, responseRate ⓓ}
ratingAvg ⓓ, ratingCount ⓓ, trustScore ⓓ, trustLevel ⓓ
```
Index: `role + accountStatus`, `verificationStatus + createdAt`.

### 3.2 `properties/{propertyId}`
```
landlordId, landlordName ⓓ, landlordVerified ⓓ
title, description, type: apartment|house|condo|studio|room|boarding_house|townhouse
status: draft|pending_review|active|rented|inactive|rejected|removed
verificationStatus: unverified|pending|verified|rejected   # "Verified Property Badge"
priceCentavos, depositMonths, advanceMonths, otherFeesCentavos[], utilitiesIncluded[]
bedrooms, bathrooms, floorAreaSqm, maxOccupants, furnishing: unfurnished|semi|full
petsAllowed, smokingAllowed, minLeaseMonths, maxLeaseMonths, houseRules[]
amenities[], nearbyLandmarks[{label,type,distanceM}]
address: {street, barangay, city, province, zip}
location: {lat, lng, geohash}
coverImageUrl ⓓ, images: [{path, url, caption, order}]
hasPanorama ⓓ: bool, panoramaSceneCount ⓓ
stats ⓓ: {views, favorites, inquiries, applications}
availableFrom, createdAt, updatedAt
```
**Subcollections**
* `properties/{id}/panorama_scenes/{sceneId}`: `title, roomType, imagePath, imageUrl, order, isDefault, initialView:{yaw,pitch,hfov}, hotspots:[{id, type: info|scene_link|appliance, yaw, pitch, label, description, targetSceneId?, iconKey?, extra:{}}]`
* `properties/{id}/price_history/{id}`: `priceCentavos, changedAt` (price insights)
Indexes: `status+verificationStatus+city+priceCentavos`, `status+type+priceCentavos`, `status+location.geohash`, `landlordId+status`.

### 3.3 `applications/{applicationId}`
```
propertyId, propertyTitle ⓓ, landlordId, tenantId, tenantName ⓓ
status: submitted|under_review|approved|rejected|withdrawn|expired
moveInDate, leaseMonths, occupants, hasPets, smoker, message
employment: {status, employer?, monthlyIncomeCentavos?}
matchSnapshot: {compatibilityPct, suitabilityScore, breakdown:{budget,location,...}, computedAt}
trustSnapshot: {score, level}
documentIds[]                        # refs to documents
decision: {by, at, reason?}
```
Index: `landlordId+status+createdAt`, `tenantId+createdAt`, `propertyId+status`.

### 3.4 `leases/{leaseId}`
```
propertyId, propertyTitle ⓓ, applicationId, landlordId, tenantId
status: draft|pending_signature|active|renewal_pending|termination_pending|terminated|expired
startDate, endDate, monthlyRentCentavos, depositCentavos, advanceCentavos, dueDayOfMonth
terms[], documentPath (generated PDF)
signatures: {tenant:{signedAt, signatureUrl, ip?}, landlord:{...}}
renewal?: {requestedBy, requestedMonths, newRentCentavos, status}
termination?: {requestedBy, reason, effectiveDate, finalSettlementCentavos, status}
inspections: subcollection leases/{id}/inspections/{id}: {type: move_in|move_out, items:[{area,condition,notes}], photoPaths[], conductedBy, signedByBoth}
```
Index: `tenantId+status`, `landlordId+status`, `endDate` (expiry reminders).

### 3.5 `payments/{paymentId}`  (client-read-only; written by Functions)
```
leaseId, propertyId, tenantId, landlordId
type: rent|down_payment|deposit|advance|fee
periodMonth: "2026-12"   amountCentavos, lateFeeCentavos
method: gcash|maya|cash_recorded
status: pending|processing|paid|failed|refunded|disputed
dueDate, paidAt, provider: "paymongo", providerRef, checkoutUrl
receiptNumber, receiptPath
```
Index: `leaseId+periodMonth`, `tenantId+status+dueDate`, `landlordId+paidAt`.

### 3.6 `maintenance_requests/{requestId}`
```
propertyId, leaseId, tenantId, landlordId
category: plumbing|electrical|appliance|structural|roofing|pest|painting|security|other
priority: low|medium|high|urgent
title, description, mediaPaths[]
status: submitted|acknowledged|scheduled|in_progress|resolved|closed|cancelled
schedule?: {visitAt, assignedTo?, notes}
resolution?: {resolvedAt, costCentavos, notes, photoPaths[]}
statusHistory: subcollection {status, by, at, note}
linkedAlertId?
```
Index: `propertyId+createdAt`, `landlordId+status`, `tenantId+createdAt`, `propertyId+category+createdAt` (analytics).

### 3.7 `maintenance_alerts/{alertId}`  (Functions-written; landlord may update `status`)
```
propertyId, landlordId
category, riskScore (0–100), alertLevel: low|medium|high|critical
reasons[]: ["4 plumbing requests in 90 days", ...]
suggestedActions[]: ["Schedule plumbing inspection", ...]
sourceRequestIds[]
status: open|acknowledged|inspection_scheduled|resolved|dismissed
dismissReason?, reviewedBy?, reviewedAt?
modelVersion: "rules-v1"
```
Index: `landlordId+status+alertLevel`, `propertyId+createdAt`.

### 3.8 `reviews/{reviewId}`
```
leaseId, propertyId, reviewerId, revieweeId, direction: tenant_to_landlord|landlord_to_tenant
ratings: {overall, communication, ...}   # tenant→landlord: property accuracy, responsiveness, fairness
                                          # landlord→tenant: payment, communication, rules, property care
comment, status: published|flagged|removed|under_appeal
appeal?: {reason, status: open|upheld|overturned, resolvedBy}
```
Unique per (leaseId, reviewerId) → use doc ID `${leaseId}_${reviewerId}`.

### 3.9 `trust_scores/{userId}`  (Functions-written)
```
score (0–100), level: new|fair|good|excellent|flagged
components: {verification, ratings, paymentReliability, rentalHistory, reportsPenalty}
inputs: {onTimePaymentRate, completedLeases, avgRating, confirmedReports}
history subcollection {score, reason, at}
```

### 3.10 `conversations/{conversationId}` and `messages`
The requested `messages` collection is modelled as a subcollection under a conversation document (needed for inbox listing and unread counts).
```
conversations/{id}: participantIds[2], propertyId?, lastMessage:{text,senderId,at}, unreadCount:{uid:int}, createdAt
conversations/{id}/messages/{msgId}: senderId, type: text|image|file|system, text, mediaPath?, readBy[], sentAt
```
Deterministic ID `${propertyId}_${tenantId}_${landlordId}` prevents duplicate threads. Index: `participantIds array-contains + lastMessage.at desc`.

### 3.11 `notifications/{notificationId}`
```
userId, type: application|visit|lease|payment|rent_due|maintenance|alert|message|verification|system
title, body, data:{route, entityId}, isRead, createdAt
```
Index: `userId+isRead+createdAt`. Created by Functions, FCM sent in same trigger.

### 3.12 `visit_schedules/{visitId}`
```
propertyId, tenantId, landlordId, requestedAt/proposedStart, proposedEnd
status: requested|confirmed|rescheduled|declined|cancelled|completed|no_show
type: in_person|virtual, notes, rescheduleHistory[{from,to,by}]
```
Index: `landlordId+status+proposedStart`, `tenantId+proposedStart`.

### 3.13 `favorites/{userId_propertyId}`
```
userId, propertyId, propertySnapshot ⓓ{title,price,cover}, createdAt, compareSelected: bool
```
Doc ID `${userId}_${propertyId}` → idempotent toggle.

### 3.14 `documents/{documentId}`
```
ownerId, relatedType: user|property|lease|payment|maintenance, relatedId
docType: government_id|selfie|business_permit|property_title|tax_declaration|lease_pdf|receipt|inspection|other
storageBucket, storagePath (never a public URL for private buckets), mimeType, sizeBytes
verification: {status: pending|approved|rejected, reviewedBy, reviewedAt, reason}
visibleTo[]: uids          # access list for Document Center
```

### 3.15 Additional collections (required by manuscript/admin features)
* `reports/{id}`: `reporterId, targetType(listing|user|message|review), targetId, reason, details, status(open|investigating|resolved|dismissed), resolution, handledBy`
* `disputes/{id}`: `leaseId|paymentId, raisedBy, against, category, evidence[], status, adminNotes, outcome`
* `fraud_flags/{id}`: `targetType, targetId, signals[], score, status, reviewedBy` (written by Functions/rules like duplicate photos, price far below market, many listings from new account)
* `analytics_daily/{landlordId_yyyyMMdd}` and `system_stats/{yyyyMMdd}`: pre-aggregated counters for dashboards (avoid expensive scans)
* `audit_logs/{id}`: `actorId, action, target, at` (admin actions)
* `app_config/{key}`: matching weights, fee rates, feature flags

---

## 4. Entity Relationship Diagram

```mermaid
erDiagram
    USERS ||--o| TRUST_SCORES : has
    USERS ||--o{ PROPERTIES : "lists (landlord)"
    USERS ||--o{ APPLICATIONS : submits
    USERS ||--o{ FAVORITES : saves
    USERS ||--o{ DOCUMENTS : owns
    USERS ||--o{ NOTIFICATIONS : receives
    USERS }o--o{ CONVERSATIONS : participates
    USERS ||--o{ REPORTS : files

    PROPERTIES ||--o{ PANORAMA_SCENES : contains
    PROPERTIES ||--o{ APPLICATIONS : receives
    PROPERTIES ||--o{ VISIT_SCHEDULES : hosts
    PROPERTIES ||--o{ FAVORITES : "favorited in"
    PROPERTIES ||--o{ LEASES : "leased as"
    PROPERTIES ||--o{ MAINTENANCE_REQUESTS : has
    PROPERTIES ||--o{ MAINTENANCE_ALERTS : "risk flagged"
    PROPERTIES ||--o{ REVIEWS : rated

    APPLICATIONS ||--o| LEASES : "approved into"
    LEASES ||--o{ PAYMENTS : bills
    LEASES ||--o{ INSPECTIONS : records
    LEASES ||--o{ MAINTENANCE_REQUESTS : "raised under"
    LEASES ||--o{ REVIEWS : "enables"
    LEASES ||--o{ DISPUTES : "may have"
    LEASES ||--o{ DOCUMENTS : "generates"

    MAINTENANCE_REQUESTS }o--o| MAINTENANCE_ALERTS : "contributes to"
    CONVERSATIONS ||--o{ MESSAGES : contains
    REVIEWS }o--|| TRUST_SCORES : "feeds"
    PAYMENTS }o--|| TRUST_SCORES : "reliability feeds"
    REPORTS }o--o| FRAUD_FLAGS : "may trigger"
```

Cardinality notes: a `lease` is exactly one tenant + one landlord + one property; one `application` creates at most one `lease`; `reviews` require a completed/active lease (one per reviewer per lease); `trust_scores` is 1:1 with `users`.

---

## 5. Feature Modules (and role mapping)

| # | Module (manuscript) | Feature folders | Tenant | Landlord | Admin |
|---|---|---|---|---|---|
| 1 | Property Discovery & Visualization | property, search, favorites, comparison, map, panorama | ✔ browse, filter, compare, 3D, map | ✔ listings, images, 360 upload, hotspots | ✔ verify/manage listings |
| 2 | Auth & Identity Verification | auth, verification, profile, documents | ✔ register, ID, profile | ✔ landlord verification | ✔ verify users |
| 3 | Automated Lease Matching | matching, applications | ✔ scores | ✔ screening, approve/reject | — |
| 4 | Visit & Lease Management | visits, leases | ✔ | ✔ | ✔ read |
| 5 | Payment & Transactions | payments | ✔ pay, history, receipts | ✔ monitoring | ✔ transaction monitoring |
| 6 | Maintenance & Predictive AI | maintenance, predictive_maintenance | ✔ request/track | ✔ monitor, alerts, schedule | ✔ read |
| 7 | Communication & Notifications | messaging, notifications | ✔ | ✔ | ✔ announcements |
| 8 | Analytics & Dashboard | analytics | — | ✔ occupancy, income, listing performance | ✔ system analytics |
| 9 | Reviews, Ratings & Trust | reviews_trust | ✔ | ✔ | ✔ appeals |
| 10 | System Administration | admin | — | — | ✔ users, properties, reports, fraud, disputes |

Cloud Functions modules: `auth/` (role custom claims), `notifications/` (FCM fan-out + rent reminders cron), `payments/` (checkout creation, webhook, receipts), `maintenance/` (risk engine), `trust/` (recompute on review/payment/report), `fraud/`, `analytics/` (daily aggregation).

---

## 6. Recommended Packages

Install with `flutter pub add` so you get current compatible versions (I'm deliberately not pinning versions from memory).

```powershell
flutter pub add flutter_riverpod riverpod_annotation go_router freezed_annotation json_annotation fpdart equatable
flutter pub add firebase_core firebase_auth cloud_firestore firebase_messaging cloud_functions firebase_app_check
flutter pub add firebase_storage
flutter pub add flutter_map latlong2 geolocator geocoding geoflutterfire_plus flutter_map_marker_cluster
flutter pub add webview_flutter
flutter pub add flutter_local_notifications
flutter pub add image_picker file_picker flutter_image_compress cached_network_image shimmer
flutter pub add intl uuid fl_chart pdf printing url_launcher share_plus signature permission_handler
flutter pub add flutter_secure_storage shared_preferences connectivity_plus logger
flutter pub add --dev build_runner riverpod_generator freezed json_serializable flutter_lints mocktail fake_cloud_firestore firebase_auth_mocks integration_test custom_lint riverpod_lint
```

Backend: `firebase-functions`, `firebase-admin`, `zod`, `axios` (PayMongo), `date-fns`. Tooling: Firebase CLI, FlutterFire CLI.

Notes: `flutter_map` OSM tiles require a proper `userAgentPackageName` and respect the OSM tile usage policy (fine for a capstone; use a tile provider such as MapTiler/Stadia free tier if you go public). Nominatim is rate-limited to 1 req/s — debounce geocoding.

---

## 7. Development Roadmap

| Phase | Deliverable | Key output | Est. (solo/pair) |
|---|---|---|---|
| 1 | Architecture, schema, ERD (this doc) | Docs + scaffold | 2–3 d |
| 2 | Firebase setup, Auth, user mgmt, role routing, security rules v1 | Login/register/ID upload | 1–1.5 wk |
| 3 | Property module (CRUD, images, verification status) | Landlord listings | 1 wk |
| 4 | Search & filtering, favorites, comparison | Tenant discovery | 1 wk |
| 5 | Maps & geolocation (nearby, manual place search) | Map screen | 4–5 d |
| 6 | Pannellum viewer + hotspot editor | 3D tours | 1 wk |
| 7 | Matching engine + scores | Compatibility/suitability | 4–5 d |
| 8 | Applications, visits, leases (e-sign, renewal, termination, inspection) | Rental lifecycle | 1.5–2 wk |
| 9 | Payments (PayMongo sandbox, receipts, reminders) | GCash/Maya flow | 1 wk |
| 10 | Maintenance requests/tracking/scheduling | Reactive maintenance | 4–5 d |
| 11 | Predictive maintenance function + alert review UI | AI alerts | 4–5 d |
| 12 | Messaging + FCM + in-app notifications | Comms | 1 wk |
| 13 | Reviews, trust score, appeals | Reputation | 4–5 d |
| 14 | Landlord analytics dashboards | Charts | 4–5 d |
| 15 | Admin role screens (in-app) | Verification, reports, fraud, disputes | 1–1.5 wk |
| 16 | Testing (unit/widget/integration, ISO 25010 instruments), deployment, documentation | APK + Chapters 4–5 support | 1–1.5 wk |

Build order rationale: auth → listings → discovery → leasing → money → maintenance → social/trust → admin, so every phase ends with a demo-able vertical slice. Phases 4–7 can be reordered if the panel wants 3D tours demoed early.

### Phase 1 exit checklist
- [x] Architecture & integration decisions (Supabase dropped; Firebase Storage used)
- [x] Folder structure
- [x] Firestore schema (14 requested collections + reports, disputes, fraud_flags, analytics, audit_logs, app_config)
- [x] ERD
- [x] Feature modules and package list
- [x] Roadmap
- [x] Decisions confirmed

### Decisions (all confirmed)
See section 1.2.

