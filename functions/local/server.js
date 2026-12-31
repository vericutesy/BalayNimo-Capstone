// Runs the Cloud Functions on this laptop. Keep this window open while testing.
const path = require("path");
const os = require("os");

process.env.GOOGLE_APPLICATION_CREDENTIALS = path.join(os.homedir(), "Documents", "balaynimo-key.json");
process.env.GCLOUD_PROJECT = "balaynimo-capstone";
process.env.FIREBASE_CONFIG = JSON.stringify({ projectId: "balaynimo-capstone" });

const fns = require("../lib/index.js");
const { getFirestore } = require("firebase-admin/firestore");
const db = getFirestore();

async function run(name, event) {
  try {
    await fns[name].run(event);
  } catch (e) {
    console.error(name, "failed:", e.message);
  }
}

// written: runs on every change. created: runs only for new documents.
function watch(label, query, { written = [], created = [] }, params) {
  const cache = new Map();
  let first = true;
  query.onSnapshot(
    (snap) => {
      for (const change of snap.docChanges()) {
        const doc = change.doc;
        const key = doc.ref.path;
        const missing = { exists: false, data: () => undefined, ref: doc.ref };
        const before = cache.get(key) || missing;
        const after = change.type === "removed" ? missing : doc;
        if (change.type === "removed") cache.delete(key);
        else cache.set(key, doc);
        if (first) continue; // do not repeat old history
        console.log(new Date().toLocaleTimeString(), label, change.type);
        const p = params ? params(doc) : { id: doc.id, uid: doc.id };
        for (const name of written) run(name, { data: { before, after }, params: p });
        if (change.type === "added") {
          for (const name of created) run(name, { data: doc, params: p });
        }
      }
      first = false;
    },
    (e) => console.error(label, "listener stopped:", e.message),
  );
}

watch("application", db.collection("applications"), { written: ["onApplicationWritten"] });
watch("lease", db.collection("leases"), { written: ["onLeaseWritten"] });
watch("repair", db.collection("maintenance_requests"), {
  written: ["onMaintenanceStatus", "onMaintenanceWrite"],
});
watch("repair comment", db.collectionGroup("updates"), { created: ["onMaintenanceComment"] },
  (d) => ({ id: d.ref.parent.parent.id, uid: d.id }));
watch("listing", db.collection("properties"), { written: ["onPropertyReviewed", "onListingSubmitted"] });
watch("chat", db.collectionGroup("messages"), { created: ["onMessageCreated"] },
  (d) => ({ cid: d.ref.parent.parent.id, mid: d.id }));
watch("notification", db.collection("notifications"), { written: ["onNotificationWritten"] });
watch("user", db.collection("users"), { written: ["onPredictiveOptIn", "onVerificationChanged"] });
watch("review", db.collection("reviews"), { written: ["onReviewWritten"] });
watch("report", db.collection("reports"), { created: ["onReportCreated"] });

// Demo payments: no real money is moved.
const { FieldValue } = require("firebase-admin/firestore");
const pricing = require("../lib/pricing.js");

async function demoPay(request) {
  const r = request.data();
  try {
    if (!["rent", "deposit", "advance"].includes(r.type)) return;
    const l = (await db.doc(`leases/${r.leaseId}`).get()).data();
    if (!l || l.tenantId !== r.userId) return console.log("payment refused: not the tenant");

    const today = pricing.toCalendar(new Date());
    const lease = {
      ...l,
      startDate: pricing.toCalendar(l.startDate.toDate()),
      endDate: pricing.toCalendar(l.endDate.toDate()),
    };
    const calc = pricing.amountDue(lease, r.type, r.period || null, today);
    if (calc.error) return console.log("payment refused:", calc.error);

    const id = pricing.paymentId(r.leaseId, r.type, r.period || null);
    const ref = db.doc(`payments/${id}`);
    if ((await ref.get()).data()?.status === "paid") return;

    await ref.set({
      leaseId: r.leaseId,
      propertyId: l.propertyId,
      propertyTitle: l.propertyTitle,
      tenantId: l.tenantId,
      tenantName: l.tenantName,
      landlordId: l.landlordId,
      landlordName: l.landlordName,
      type: r.type,
      period: r.type === "rent" ? r.period : null,
      amountCentavos: calc.amountCentavos,
      lateFeeCentavos: calc.lateFeeCentavos,
      status: "paid",
      method: r.method,
      receiptNo: pricing.receiptNumber(today, id),
      demo: true,
      paidAt: FieldValue.serverTimestamp(),
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });

    const peso = (calc.amountCentavos / 100).toFixed(2);
    for (const [userId, who] of [[l.tenantId, "t"], [l.landlordId, "l"]]) {
      await db.doc(`notifications/paid_${id}_${who}`).set({
        userId,
        type: "payment_received",
        title: "Payment received (demo)",
        body: `PHP ${peso} for ${l.propertyTitle} was recorded.`,
        data: { route: `/leases/${r.leaseId}/payments` },
        read: false,
        createdAt: FieldValue.serverTimestamp(),
      });
    }
    console.log("demo payment recorded:", id);
  } finally {
    await request.ref.delete();
  }
}

db.collection("payment_requests").onSnapshot((snap) => {
  for (const change of snap.docChanges()) {
    if (change.type === "added") demoPay(change.doc).catch((e) => console.error("payment failed:", e.message));
  }
});

// Timed jobs: run at startup, then every hour.
async function timedJobs() {
  for (const name of ["rentReminders", "predictiveRefresh", "trustRefresh"]) {
    await run(name, {});
  }
  console.log(new Date().toLocaleTimeString(), "timed jobs finished");
}
timedJobs();
setInterval(timedJobs, 60 * 60 * 1000);

console.log("BalayNimo server is running. Press Ctrl+C to stop.");