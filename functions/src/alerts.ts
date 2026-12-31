import { FieldValue, Timestamp, getFirestore } from "firebase-admin/firestore";
import { onDocumentWritten } from "firebase-functions/v2/firestore";
import { onSchedule } from "firebase-functions/v2/scheduler";

import {
  ExistingAlert,
  RequestLite,
  assess,
  decideAlert,
  suggestedAction,
} from "./predictive";

const REGION = "asia-southeast1";

type Doc = FirebaseFirestore.DocumentData;

function toLite(d: Doc): RequestLite {
  return {
    createdAt: (d.createdAt as Timestamp | undefined)?.toDate() ?? new Date(),
    resolvedAt: (d.resolvedAt as Timestamp | undefined)?.toDate() ?? null,
    priority: d.priority ?? "medium",
    costCentavos: typeof d.costCentavos === "number" ? d.costCentavos : null,
    status: d.status ?? "open",
  };
}

/** Landlords must opt in (users/{uid}.settings.predictiveMaintenance == true). */
async function isOptedIn(landlordId: string): Promise<boolean> {
  const snap = await getFirestore().doc(`users/${landlordId}`).get();
  return snap.data()?.settings?.predictiveMaintenance === true;
}

async function upsertAlert(
  landlordId: string,
  propertyId: string,
  propertyTitle: string,
  category: string,
  history: RequestLite[],
): Promise<void> {
  const db = getFirestore();
  const id = `${propertyId}_${category}`;
  const ref = db.doc(`maintenance_alerts/${id}`);
  const a = assess(history, new Date());

  const snap = await ref.get();
  const d = snap.data();
  const existing: ExistingAlert | null = snap.exists
    ? { status: d!.status, riskScore: d!.riskScore }
    : null;
  const decision = decideAlert(existing, a.risk);

  if (decision === "delete") {
    await ref.delete();
    return;
  }
  if (decision === "keep") return;

  await ref.set(
    {
      landlordId,
      propertyId,
      propertyTitle,
      category,
      riskScore: a.risk,
      level: a.level,
      reasons: a.reasons,
      suggestedAction: suggestedAction(category),
      predictedNext: a.predictedNext ? Timestamp.fromDate(a.predictedNext) : null,
      requestsLast12Months: a.requestsLast12Months,
      status: "active",
      generatedAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    },
    { merge: true },
  );

  if (a.level === "high") {
    const month = new Date().toISOString().slice(0, 7);
    try {
      await db.doc(`notifications/pm_${id}_${month}`).create({
        userId: landlordId,
        type: "predictive_alert",
        title: "Maintenance risk detected",
        body: `${propertyTitle}: ${category} problems are likely to recur.`,
        data: { propertyId, category },
        read: false,
        createdAt: FieldValue.serverTimestamp(),
      });
    } catch {
      /* already notified this month */
    }
  }
}

/** Recomputes every alert of one landlord from their full repair history. */
export async function recomputeForLandlord(landlordId: string): Promise<void> {
  const db = getFirestore();
  const snap = await db
    .collection("maintenance_requests")
    .where("landlordId", "==", landlordId)
    .limit(2000)
    .get();

  const groups = new Map<string, { propertyId: string; title: string; category: string; items: RequestLite[] }>();
    for (const doc of snap.docs) {
    const d = doc.data();
    const key = `${d.propertyId}_${d.category}`;
    const g = groups.get(key) ?? { propertyId: d.propertyId, title: d.propertyTitle ?? "", category: d.category, items: [] as RequestLite[] };
    g.items.push(toLite(d));
    groups.set(key, g);
  }
  for (const g of groups.values()) {
    await upsertAlert(landlordId, g.propertyId, g.title, g.category, g.items);
  }

  // Alerts whose history has disappeared entirely are stale.
  const alerts = await db.collection("maintenance_alerts").where("landlordId", "==", landlordId).get();
  for (const a of alerts.docs) {
    if (!groups.has(a.id)) await a.ref.delete();
  }
}

/** Keeps one (property, category) alert fresh whenever a request changes. */
export const onMaintenanceWrite = onDocumentWritten(
  { document: "maintenance_requests/{id}", region: REGION },
  async (event) => {
    const d = event.data?.after.data() ?? event.data?.before.data();
    if (!d?.landlordId || !d.propertyId || !d.category) return;
    if (!(await isOptedIn(d.landlordId))) return;

    const snap = await getFirestore()
      .collection("maintenance_requests")
      .where("propertyId", "==", d.propertyId)
      .where("category", "==", d.category)
      .get();
    await upsertAlert(d.landlordId, d.propertyId, d.propertyTitle ?? "", d.category, snap.docs.map((s) => toLite(s.data())));
  },
);

/** When a landlord switches the feature on, build their alerts straight away. */
export const onPredictiveOptIn = onDocumentWritten(
  { document: "users/{uid}", region: REGION },
  async (event) => {
    const before = event.data?.before.data()?.settings?.predictiveMaintenance === true;
    const after = event.data?.after.data()?.settings?.predictiveMaintenance === true;
    if (!before && after) await recomputeForLandlord(event.params.uid);
    if (before && !after) {
      const db = getFirestore();
      const old = await db.collection("maintenance_alerts").where("landlordId", "==", event.params.uid).get();
      await Promise.all(old.docs.map((a) => a.ref.delete()));
    }
  },
);

/** Nightly refresh so time-based signals (due dates, lapsed patterns) stay current. */
export const predictiveRefresh = onSchedule(
  { region: REGION, schedule: "30 2 * * *", timeZone: "Asia/Manila" },
  async () => {
    const landlords = await getFirestore()
      .collection("users")
      .where("settings.predictiveMaintenance", "==", true)
      .limit(500)
      .get();
    for (const l of landlords.docs) await recomputeForLandlord(l.id);
  },
);
