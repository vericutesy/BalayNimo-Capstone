# BalayNimo User Manual

BalayNimo helps tenants find a home and helps landlords manage it: listings with 3D room tours, applications, lease signing, rent payments, repairs, chat and reviews, all in one Android app. English only for now.

Button names below match the app; if a label differs slightly on your build, look for the same icon.

## 1. Getting started (everyone)

1. **Create account**: choose **Tenant** or **Landlord**, enter name, mobile number, email and a password (8+ characters). Admin accounts are created by the system owner, not in the app.
2. **Log in** with your email and password. You land on your own home screen. Forgot your password? Tap **Forgot password?** on the login screen and we email you a reset link.
3. **Account tab** holds your profile, verification, messages (chat icon) and notifications (bell icon). A red badge means something new.
4. If your account is suspended you see a notice and cannot use the app; contact the administrator.

**Why verification?** Tenants need it to apply and landlords need it to publish listings. It protects both sides from fake accounts. Your ID photos are visible only to you and the admins.

### Verify your account
Account, then **Verify identity**: take or choose a clear photo of a valid ID and a selfie, submit. An admin reviews it. If rejected you see the reason; fix it and submit again.

## 2. Tenant guide

### Find a home
- **Explore** lists active, admin-approved listings. Use **search**, **filters** (price, type, bedrooms, pets, smoking, furnishing, amenities, availability, 360 tour) and **sort** (newest, price, nearest, best match).
- **Map** shows listings as pins. Tap **My location** to see what is near you (the app asks for location permission; you can deny it and search by place name instead).
- Tap the **heart** to save a listing (Saved tab). Add up to 3 listings to **Compare** for a side-by-side table.

### Get matched
Account, **My preferences**: budget, people, pets, smoking, lease length, preferred areas and lifestyle. Listings then show a **match %**, and a listing page explains the score criterion by criterion, including any dealbreakers (for example "pets not allowed"). Suitability also considers how trusted the listing and landlord are.

### Look closely
On a listing: photos, facts, **View 360 tour** (drag to look around, tap hotspots, follow arrows to other rooms), the map, **landlord rating**, and **Move-in cost** (deposit plus advance). Use **Message the landlord** to ask questions before applying.

### Apply and sign
1. **Apply to rent**: choose move-in date, lease length, number of occupants and add a short message. You can apply once per listing.
2. The landlord may propose a **visit**; confirm or decline it. You can **withdraw** an application before a decision.
3. When approved, the landlord creates a lease. Open **Account, My lease**, read the terms and tap **Agree and sign**. The lease is Active once both of you have signed.

### Pay rent
Lease, then **Payments and receipts**. Pay the deposit, advance and each month's rent with **GCash or Maya** through the secure checkout. Each payment gets a receipt number. Rent is due on the day shown; after a 3-day grace period a 3% late fee applies for that month. You get reminders 3 days before, on the due day, and when overdue.

### Report a repair
Account, **Maintenance**, **Report an issue**: pick a category and priority, describe it, add up to 4 photos. Follow the status (Open, Acknowledged, Scheduled, In progress, Resolved), add comments, then **confirm** the fix or **reopen** it if it is not fixed.

### Renew or end a lease
On the lease: **Request renewal** (choose how long) or **Request early termination** (give a reason). The landlord accepts or declines. Add a **move-in inspection** record and ask the landlord to acknowledge it.

### Reviews and reputation
After the lease ends, or has run 30 days, tap **Rate your landlord** on the lease (1 to 5 stars, optional comment). One review per lease, and it cannot be edited. **My reputation** (Account) shows your trust score and what it is made of. If a review about you is unfair, tap **Appeal this review**; an admin decides.

### Report a problem
**Report this listing** (listing page) or **Report a problem with this lease** (lease page) tells the admins about scams, fake listings, abuse or payment disputes. You can report each item once.

## 3. Landlord guide

### Publish a listing
1. Verify your account first.
2. **My listings, add**: fill in details, price, deposit and advance months, house rules and amenities, upload at least 3 photos, and **drop the pin** on the map (address fields prefill).
3. **Submit for review**. An admin approves it, and then it is Active and tenants can see it. Editing an active listing sends it back to review. You can deactivate, mark as rented or reactivate it. Only drafts can be deleted.
4. **Add 360 tour**: upload a 2:1 panorama per room, add hotspots (Info, Appliance, Go-to-room), then **Save view**.

### Handle applications
**Applications received** shows each applicant with a match score and their verification and trust. Open one to **propose a visit**, **approve** or **reject** (with a reason), and **Message the applicant**.

### Create and manage leases
For an approved application tap **Create lease**: rent, due day (1 to 28), deposit, advance, start and end dates, terms. Sign it; the tenant signs next. You can answer renewal and termination requests and record inspections.

### Get paid
**Payments received** (Account) lists payments with receipts and shows what is overdue. Money moves through PayMongo; you do not mark anything paid by hand.

### Repairs
**Maintenance requests**: acknowledge, schedule a visit, start work, and mark **resolved** with the cost. Tenants confirm or reopen. Resolving within the target time (urgent 24 h, high 72 h, medium 7 days, low 14 days) improves your trust score.

### Maintenance insights (optional)
Account, **Maintenance insights**, switch on predictive alerts. The app looks at repair history per property and warns when a problem is likely to repeat, with the reasons and a suggested action. You can dismiss or mark each one as handled.

### Analytics
Account, **Analytics**: income this month and over 12 months, occupancy, collection rate, overdue rent, leases ending soon, repair statistics and cost, and a funnel from views to leases per listing. Figures are calculated from your own data.

### Reputation
**My reputation** shows your trust score (reviews, repair response, verification, experience). New landlords start near the middle, not at zero. Rate your tenants after a lease and appeal unfair reviews.

## 4. Admin guide

Admins sign in with an admin account and see six tabs:

| Tab | What you do |
|---|---|
| **Overview** | See how many items wait for you, platform counts and money received in the last 30 days. Pull down to refresh |
| **Verification** | Open a pending user, check the ID and selfie, **Approve** or **Reject** with a reason |
| **Listings** | Review submitted listings; approve or reject with a reason. Check the risk hints before approving |
| **Users** | See the latest 200 users with their verification status; **Suspend** or **Reactivate** (you cannot suspend admins or yourself) |
| **Moderation** | **Fraud flags** (risk score with the reasons; Clear or Confirm), **Reports** from users (Resolve or Dismiss with a note), **Review appeals** (Hide review or Keep review) |
| **Payments** | Read-only list of the latest 100 transactions with filters and totals; "Stuck" means pending over 24 hours |

Every decision is written to the audit log. Flags are hints from simple rules, not proof: look at the listing before acting.

## 5. Tips and troubleshooting

| Problem | What to try |
|---|---|
| "Index required" error | The system owner must deploy the Firestore indexes (see the release guide) |
| 360 tour stays blank | Needs internet; check the connection, reopen the tour |
| No location | Allow location permission in Android settings or search by place name |
| Payment page did not return | Reopen **Payments and receipts**; a paid item flips to Paid within seconds. If it stays Pending for a day, contact the landlord or admin |
| No push notification | Allow notifications for the app in Android settings; the bell list always works |
| Cannot apply or publish | Your account must be verified first |
| Cannot review yet | A lease can be reviewed after it ends or has run 30 days |

## 6. Privacy in short

We store your profile, listings, leases, payments (receipts, not card numbers), messages and the photos you upload. ID photos are private to you and admins. Payment card or wallet details are handled by PayMongo, never stored by BalayNimo. Reviews of landlords are visible to other users; reviews of tenants are private to the landlord, the tenant and admins.
