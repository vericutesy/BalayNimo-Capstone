import { initializeApp } from "firebase-admin/app";
import { FieldValue, Timestamp, getFirestore } from "firebase-admin/firestore";
import { defineSecret, defineString } from "firebase-functions/params";
import { HttpsError, onCall, onRequest } from "firebase-functions/v2/https";
import { onSchedule } from "firebase-functions/v2/scheduler";

import { CheckoutSession, createCheckoutSession, parsePaidEvent } from "./paymongo";
import {
  LeaseLite,
  PaymentType,
  ReminderKind,
  amountDue,
  dueDateFor,
  paymentId as makePaymentId,
  periodKey,
  receiptNumber,
  reminderKind,
  toCalendar,
} from "./pricing";
import { verifyPaymongoSignature } from "./signature";

initializeApp();
const db = getFirestore();
const REGION = "asia-southeast1";

// Secrets are set with `firebase functions:secrets:set`; never committed.
const PAYMONGO_SECRET_KEY = defineSecret("PAYMONGO_SECRET_KEY");
const PAYMONGO_WEBHOOK_SECRET = defineSecret("PAYMONGO_WEBHOOK_SECRET");
const SUCCESS_URL = defineString("PAYMENT_SUCCESS_URL", { default: "https://example.com/payment-success" });
const CANCEL_URL = defineString("PAYMENT_CANCEL_URL", { default: "https://example.com/payment-cancelled" });

const TYPES: PaymentType[] = ["rent", "deposit", "advance"];
const SESSION_REUSE_MS = 25 * 60_000;

function toLeaseLite(d: FirebaseFirestore.DocumentData): LeaseLite {
  return {
    rentCentavos: d.rentCentavos,
    depositCentavos: d.depositCentavos,
    advanceCentavos: d.advanceCentavos,
    paymentDueDay: d.paymentDueDay,
    startDate: toCalendar((d.startDate as Timestamp).toDate()),
    endDate: toCalendar((d.endDate as Timestamp).toDate()),
    status: d.status,
  };
}

async function notify(
  userId: string,
  id: string,
  type: string,
  title: string,
  body: string,
  data: Record<string, string>,
): Promise<void> {
  try {
    // create() fails if the id already exists, which de-duplicates reminders.
    await db.doc(`notifications/${id}`).create({
      userId,
      type,
      title,
      body,
      data,
      read: false,
      createdAt: FieldValue.serverTimestamp(),
    });
  } catch {
    /* already sent */
  }
}

/** Tenant asks to pay a rent month, the deposit, or the advance. Returns a PayMongo checkout URL. */
export const createCheckout = onCall(
  { region: REGION, secrets: [PAYMONGO_SECRET_KEY] },
  async (req) => {
    const uid = req.auth?.uid;
    if (!uid) throw new HttpsError("unauthenticated", "Sign in first.");

    const { leaseId, type, period } = (req.data ?? {}) as {
      leaseId?: string;
      type?: PaymentType;
      period?: string | null;
    };
    if (!leaseId || !type || !TYPES.includes(type)) {
      throw new HttpsError("invalid-argument", "leaseId and a valid type are required.");
    }

    const leaseSnap = await db.doc(`leases/${leaseId}`).get();
    if (!leaseSnap.exists) throw new HttpsError("not-found", "Lease not found.");
    const lease = leaseSnap.data()!;
    if (lease.tenantId !== uid) {
      throw new HttpsError("permission-denied", "Only the tenant can pay this lease.");
    }

    const today = toCalendar(new Date());
    const calc = amountDue(toLeaseLite(lease), type, period ?? null, today);
    if ("error" in calc) throw new HttpsError("failed-precondition", calc.error);
    if (calc.amountCentavos < 2000) {
      // PayMongo's minimum is PHP 20.00.
      throw new HttpsError("failed-precondition", "Amount is below the minimum payable.");
    }

    const id = makePaymentId(leaseId, type, period ?? null);
    const ref = db.doc(`payments/${id}`);
    const existing = await ref.get();
    const ex = existing.data();
    if (ex?.status === "paid") throw new HttpsError("already-exists", "Already paid.");

    const createdMs = (ex?.sessionCreatedAt as Timestamp | undefined)?.toMillis() ?? 0;
    if (
      ex?.status === "pending" &&
      ex.checkoutUrl &&
      ex.amountCentavos === calc.amountCentavos &&
      Date.now() - createdMs < SESSION_REUSE_MS
    ) {
      return { paymentId: id, checkoutUrl: ex.checkoutUrl as string };
    }

    const label =
      type === "rent" ? `Rent ${period} - ${lease.propertyTitle}` : `${type === "deposit" ? "Security deposit" : "Advance rent"} - ${lease.propertyTitle}`;

    let session: CheckoutSession;
    try {
      session = await createCheckoutSession(PAYMONGO_SECRET_KEY.value(), {
        amountCentavos: calc.amountCentavos,
        name: label.slice(0, 100),
        description: `BalayNimo payment ${id}`,
        paymentId: id,
        successUrl: SUCCESS_URL.value(),
        cancelUrl: CANCEL_URL.value(),
      });
    } catch {
      throw new HttpsError("unavailable", "Payment provider is unavailable. Try again.");
    }

    await ref.set(
      {
        leaseId,
        propertyId: lease.propertyId,
        propertyTitle: lease.propertyTitle,
        tenantId: lease.tenantId,
        tenantName: lease.tenantName,
        landlordId: lease.landlordId,
        landlordName: lease.landlordName,
        type,
        period: type === "rent" ? period : null,
        amountCentavos: calc.amountCentavos,
        lateFeeCentavos: calc.lateFeeCentavos,
        status: "pending",
        checkoutSessionId: session.id,
        checkoutUrl: session.checkoutUrl,
        sessionCreatedAt: FieldValue.serverTimestamp(),
        createdAt: ex?.createdAt ?? FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
    return { paymentId: id, checkoutUrl: session.checkoutUrl };
  },
);

/** PayMongo webhook: marks a payment paid, issues the receipt number, notifies both parties. */
export const paymongoWebhook = onRequest(
  { region: REGION, secrets: [PAYMONGO_WEBHOOK_SECRET] },
  async (req, res) => {
    if (req.method !== "POST") {
      res.status(405).send("Method not allowed");
      return;
    }
    const raw = req.rawBody?.toString("utf8") ?? "";
    const ok = verifyPaymongoSignature(
      req.header("paymongo-signature"),
      raw,
      PAYMONGO_WEBHOOK_SECRET.value(),
    );
    if (!ok) {
      res.status(401).send("Invalid signature");
      return;
    }

    const evt = parsePaidEvent(req.body);
    if (!evt) {
      res.status(200).send("Ignored");
      return;
    }

    const ref = db.doc(`payments/${evt.paymentId}`);
    const result: { paid: FirebaseFirestore.DocumentData | null } = { paid: null };
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      const d = snap.data();
      if (!snap.exists || !d || d.status === "paid") return; // unknown or already processed
      result.paid = d;
      tx.update(ref, {
        status: "paid",
        method: evt.method,
        paymongoPaymentId: evt.paymongoPaymentId,
        receiptNo: receiptNumber(toCalendar(new Date()), evt.paymentId),
        paidAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      });
    });

    if (result.paid) {
      const d = result.paid;
      const what = d.type === "rent" ? `rent for ${d.period}` : d.type === "deposit" ? "the deposit" : "the advance";
      const peso = (d.amountCentavos / 100).toLocaleString("en-PH", { minimumFractionDigits: 2 });
      await notify(d.tenantId, `paid_${evt.paymentId}_t`, "payment_received", "Payment received",
        `Your payment of PHP ${peso} for ${what} was received.`, { leaseId: d.leaseId, paymentId: evt.paymentId });
      await notify(d.landlordId, `paid_${evt.paymentId}_l`, "payment_received", "Payment received",
        `${d.tenantName} paid PHP ${peso} for ${what}.`, { leaseId: d.leaseId, paymentId: evt.paymentId });
    }
    res.status(200).send("OK");
  },
);

const REMINDER_TEXT: Record<ReminderKind, (period: string) => [string, string]> = {
  due_soon: (p) => ["Rent due in 3 days", `Your rent for ${p} is due in 3 days.`],
  due_today: (p) => ["Rent due today", `Your rent for ${p} is due today.`],
  overdue_1: (p) => ["Rent is overdue", `Your rent for ${p} is overdue. A late fee applies after the grace period.`],
  overdue_7: (p) => ["Rent is 7 days overdue", `Your rent for ${p} is a week overdue.`],
};

/** Daily 08:00 Manila time: remind tenants about unpaid rent (3 days before, due day, +1, +7). */
export const rentReminders = onSchedule(
  { region: REGION, schedule: "0 8 * * *", timeZone: "Asia/Manila" },
  async () => {
    const today = toCalendar(new Date());
    const leases = await db.collection("leases").where("status", "==", "active").limit(500).get();

    for (const doc of leases.docs) {
      const l = doc.data();
      const lite = toLeaseLite(l);
      for (const offset of [-1, 0, 1]) {
        const probe = new Date(Date.UTC(today.getUTCFullYear(), today.getUTCMonth() + offset, 1));
        const key = periodKey(probe);
        const due = dueDateFor(lite, key);
        if (!due) continue;
        const kind = reminderKind(due, today);
        if (!kind) continue;

        const pay = await db.doc(`payments/${makePaymentId(doc.id, "rent", key)}`).get();
        if (pay.data()?.status === "paid") continue;

        const [title, body] = REMINDER_TEXT[kind](key);
        await notify(l.tenantId, `rent_${doc.id}_${key}_${kind}`, "rent_reminder", title, body, {
          leaseId: doc.id,
          period: key,
        });
        if (kind === "overdue_7") {
          await notify(l.landlordId, `rent_${doc.id}_${key}_${kind}_l`, "rent_overdue", "Tenant rent overdue",
            `${l.tenantName}'s rent for ${key} is a week overdue.`, { leaseId: doc.id, period: key });
        }
      }
    }
  },
);

// Phase 11: predictive maintenance triggers and nightly refresh
export { onMaintenanceWrite, onPredictiveOptIn, predictiveRefresh } from "./alerts";

// Phase 15: fraud signals for the admin panel
export { onListingSubmitted, onReportCreated } from "./fraudJobs";

// Phase 13: trust scores
export { onReviewWritten, onVerificationChanged, trustRefresh } from "./trustJobs";

// Phase 12: change notifications, chat message notifications and FCM push
export {
  onApplicationWritten,
  onLeaseWritten,
  onMaintenanceStatus,
  onMaintenanceComment,
  onPropertyReviewed,
  onMessageCreated,
  onNotificationWritten,
} from "./triggers";
