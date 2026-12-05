import { FieldValue, Timestamp, getFirestore } from "firebase-admin/firestore";
import { onDocumentCreated, onDocumentWritten } from "firebase-functions/v2/firestore";

import { Assessment, REPORT_WINDOW_DAYS, assessListing, assessReports, shouldWriteFlag } from "./fraud";

const REGION = "asia-southeast1";
const DAY_MS = 86_400_000;

async function writeFlag(
  targetType: "property" | "user",
  targetId: string,
  title: string,
  a: Assessment,
): Promise<void> {
  const db = getFirestore();
  const ref = db.doc(`fraud_flags/${targetType}_${targetId}`);
  const snap = await ref.get();
  const ex = snap.data();
  if (!shouldWriteFlag(a, ex ? { status: String(ex.status), score: Number(ex.score) } : null)) return;
  await ref.set(
    {
      targetType,
      targetId,
      title,
      score: a.score,
      level: a.level,
      signals: a.signals,
      status: "open",
      createdAt: ex?.createdAt ?? FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    },
    { merge: true },
  );
}

/** A listing is sent for review: score it so the admin sees the risks next to the approve button. */
export const onListingSubmitted = onDocumentWritten(
  { document: "properties/{id}", region: REGION },
  async (e) => {
    const after = e.data?.after.data();
    const before = e.data?.before.data();
    if (!after || after.status !== "pending_review" || before?.status === "pending_review") return;

    const db = getFirestore();
    const city = String(after.address?.city ?? "");
    const comps = city
      ? await db
          .collection("properties")
          .where("status", "==", "active")
          .where("address.city", "==", city)
          .limit(60)
          .get()
      : null;
    const comparablePrices = (comps?.docs ?? [])
      .map((d) => d.data())
      .filter((d) => d.type === after.type && typeof d.priceCentavos === "number")
      .map((d) => d.priceCentavos as number);

    const mine = await db.collection("properties").where("landlordId", "==", after.landlordId).limit(60).get();
    const since = Date.now() - DAY_MS;
    const recent = mine.docs.filter((d) => ((d.data().createdAt as Timestamp | undefined)?.toMillis() ?? 0) >= since).length;

    const a = assessListing({
      priceCentavos: Number(after.priceCentavos ?? 0),
      description: String(after.description ?? ""),
      comparablePrices,
      landlordListingsLast24h: recent,
      imageCount: Array.isArray(after.images) ? after.images.length : 0,
    });
    await writeFlag("property", e.params.id, String(after.title ?? "Listing"), a);
  },
);

/** Several different people reporting the same listing or user raises a flag. */
export const onReportCreated = onDocumentCreated(
  { document: "reports/{id}", region: REGION },
  async (e) => {
    const r = e.data?.data();
    if (!r || (r.targetType !== "property" && r.targetType !== "user")) return;
    const db = getFirestore();
    const snap = await db
      .collection("reports")
      .where("targetType", "==", r.targetType)
      .where("targetId", "==", r.targetId)
      .limit(100)
      .get();
    const since = Date.now() - REPORT_WINDOW_DAYS * DAY_MS;
    const reporters = snap.docs
      .map((d) => d.data())
      .filter((d) => ((d.createdAt as Timestamp | undefined)?.toMillis() ?? Date.now()) >= since)
      .map((d) => String(d.reporterId));
    await writeFlag(r.targetType, String(r.targetId), String(r.targetTitle ?? r.targetId), assessReports(reporters));
  },
);
