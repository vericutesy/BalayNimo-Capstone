import { FieldValue, Timestamp, getFirestore } from "firebase-admin/firestore";
import { onDocumentWritten } from "firebase-functions/v2/firestore";
import { onSchedule } from "firebase-functions/v2/scheduler";

import { landlordTrust, tenantTrust, withinSla } from "./trust";

const REGION = "asia-southeast1";
const MAX_DOCS = 500;

/**
 * Recomputes users/{uid}.trustScore (+ breakdown) from reviews, verification,
 * payment punctuality (tenants) and maintenance responsiveness (landlords).
 * Admin SDK only: the rules forbid clients from writing these fields.
 */
export async function recomputeTrust(uid: string): Promise<void> {
  const db = getFirestore();
  const userSnap = await db.doc(`users/${uid}`).get();
  const user = userSnap.data();
  if (!user || (user.role !== "tenant" && user.role !== "landlord")) return;

  const reviews = await db
    .collection("reviews")
    .where("revieweeId", "==", uid)
    .limit(MAX_DOCS)
    .get();
  const ratings = reviews.docs
    .map((d) => d.data())
    .filter((r) => r.hidden !== true && typeof r.rating === "number")
    .map((r) => r.rating as number);
  const verified = user.verificationStatus === "verified";

  let result;
  if (user.role === "landlord") {
    const reqs = await db
      .collection("maintenance_requests")
      .where("landlordId", "==", uid)
      .limit(MAX_DOCS)
      .get();
    let resolved = 0;
    let onTime = 0;
    for (const d of reqs.docs) {
      const r = d.data();
      const created = (r.createdAt as Timestamp | undefined)?.toMillis();
      const done = (r.resolvedAt as Timestamp | undefined)?.toMillis();
      if (created === undefined || done === undefined) continue;
      resolved++;
      if (withinSla(r.priority ?? "medium", created, done)) onTime++;
    }
    const leases = await db.collection("leases").where("landlordId", "==", uid).limit(MAX_DOCS).get();
    const leaseCount = leases.docs.filter((d) =>
      ["active", "renewal_requested", "termination_requested", "terminated", "expired"].includes(d.data().status),
    ).length;
    result = landlordTrust({
      ratings,
      verified,
      slaShare: resolved === 0 ? null : onTime / resolved,
      leaseCount,
    });
  } else {
    const pays = await db.collection("payments").where("tenantId", "==", uid).limit(MAX_DOCS).get();
    const rent = pays.docs.map((d) => d.data()).filter((p) => p.type === "rent" && p.status === "paid");
    const onTime = rent.filter((p) => !(p.lateFeeCentavos > 0)).length;
    result = tenantTrust({
      ratings,
      verified,
      onTimeShare: rent.length === 0 ? null : onTime / rent.length,
    });
  }

  await db.doc(`users/${uid}`).update({
    trustScore: result.score,
    trustBreakdown: { ...result.breakdown, reviewCount: ratings.length },
    trustUpdatedAt: FieldValue.serverTimestamp(),
  });

  if (user.role === "landlord") {
    // Denormalise onto the landlord's listings so tenants (who cannot read user docs) see it in matching.
    const props = await db.collection("properties").where("landlordId", "==", uid).limit(MAX_DOCS).get();
    for (let i = 0; i < props.docs.length; i += 400) {
      const batch = db.batch();
      for (const p of props.docs.slice(i, i + 400)) batch.update(p.ref, { landlordTrustScore: result.score });
      await batch.commit();
    }
  }
}

/** New, edited, hidden or appealed review -> refresh the reviewee's score. */
export const onReviewWritten = onDocumentWritten(
  { document: "reviews/{id}", region: REGION },
  async (e) => {
    const uid = (e.data?.after.data() ?? e.data?.before.data())?.revieweeId as string | undefined;
    if (uid) await recomputeTrust(uid);
  },
);

/** Verification approved/rejected -> refresh. Ignores the function's own trustScore writes. */
export const onVerificationChanged = onDocumentWritten(
  { document: "users/{uid}", region: REGION },
  async (e) => {
    const before = e.data?.before.data();
    const after = e.data?.after.data();
    if (!after) return;
    if (before?.verificationStatus === after.verificationStatus) return;
    await recomputeTrust(e.params.uid);
  },
);

/** Nightly 02:00 Manila: payments and repairs change without any review being written. */
export const trustRefresh = onSchedule(
  { region: REGION, schedule: "0 2 * * *", timeZone: "Asia/Manila", timeoutSeconds: 540 },
  async () => {
    const db = getFirestore();
    const leases = await db
      .collection("leases")
      .where("status", "in", ["active", "renewal_requested", "termination_requested"])
      .limit(MAX_DOCS)
      .get();
    const uids = new Set<string>();
    for (const l of leases.docs) {
      uids.add(l.data().tenantId);
      uids.add(l.data().landlordId);
    }
    for (const uid of uids) {
      try {
        await recomputeTrust(uid);
      } catch {
        /* one bad user must not stop the run */
      }
    }
  },
);
