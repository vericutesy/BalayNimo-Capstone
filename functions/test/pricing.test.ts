import { test } from "node:test";
import assert from "node:assert/strict";
import { createHmac } from "node:crypto";

import {
  GRACE_DAYS,
  LeaseLite,
  amountDue,
  cal,
  dueDateFor,
  lateFee,
  paymentId,
  periodKey,
  receiptNumber,
  reminderKind,
  toCalendar,
} from "../src/pricing";
import { verifyPaymongoSignature } from "../src/signature";
import { buildCheckoutBody, parsePaidEvent } from "../src/paymongo";

const lease: LeaseLite = {
  rentCentavos: 1_000_000,
  depositCentavos: 2_000_000,
  advanceCentavos: 1_000_000,
  paymentDueDay: 5,
  startDate: cal(2027, 1, 1),
  endDate: cal(2027, 12, 31),
  status: "active",
};

test("toCalendar converts to Manila calendar dates", () => {
  // 2027-03-04 17:00 UTC is already 2027-03-05 in Manila
  assert.deepEqual(toCalendar(new Date(Date.UTC(2027, 2, 4, 17, 0))), cal(2027, 3, 5));
  assert.deepEqual(toCalendar(new Date(Date.UTC(2027, 2, 4, 15, 59))), cal(2027, 3, 4));
});

test("period keys", () => {
  assert.equal(periodKey(cal(2027, 3, 5)), "2027-03");
  assert.deepEqual(dueDateFor(lease, "2027-03"), cal(2027, 3, 5));
  assert.equal(dueDateFor(lease, "2026-12"), null);
  assert.equal(dueDateFor(lease, "2028-01"), null);
  assert.equal(dueDateFor(lease, "2027-13"), null);
  assert.equal(dueDateFor(lease, "garbage"), null);
});

test("late fee only after the grace period", () => {
  const due = cal(2027, 3, 5);
  assert.equal(lateFee(1_000_000, due, cal(2027, 3, 5)), 0);
  assert.equal(lateFee(1_000_000, due, cal(2027, 3, 5 + GRACE_DAYS)), 0);
  assert.equal(lateFee(1_000_000, due, cal(2027, 3, 6 + GRACE_DAYS)), 30_000);
  assert.equal(lateFee(1_000_000, due, cal(2027, 2, 1)), 0);
});

test("amountDue by type", () => {
  const today = cal(2027, 3, 5);
  assert.deepEqual(amountDue(lease, "deposit", null, today), { amountCentavos: 2_000_000, lateFeeCentavos: 0 });
  assert.deepEqual(amountDue(lease, "advance", null, today), { amountCentavos: 1_000_000, lateFeeCentavos: 0 });
  assert.deepEqual(amountDue(lease, "rent", "2027-03", today), { amountCentavos: 1_000_000, lateFeeCentavos: 0 });
  assert.deepEqual(amountDue(lease, "rent", "2027-03", cal(2027, 3, 20)), { amountCentavos: 1_030_000, lateFeeCentavos: 30_000 });
});

test("amountDue rejects bad input", () => {
  const today = cal(2027, 3, 5);
  assert.ok("error" in amountDue({ ...lease, status: "pending_signature" }, "rent", "2027-03", today));
  assert.ok("error" in amountDue(lease, "rent", null, today));
  assert.ok("error" in amountDue(lease, "rent", "2030-01", today));
});

test("payment ids are deterministic per obligation", () => {
  assert.equal(paymentId("L1", "rent", "2027-03"), "L1_rent_2027-03");
  assert.equal(paymentId("L1", "deposit", null), "L1_deposit");
});

test("receipt numbers are stable and well formed", () => {
  const a = receiptNumber(cal(2027, 3, 9), "L1_rent_2027-03");
  assert.match(a, /^BN-202703-[0-9A-F]{6}$/);
  assert.equal(a, receiptNumber(cal(2027, 3, 20), "L1_rent_2027-03"));
  assert.notEqual(a, receiptNumber(cal(2027, 3, 9), "L1_rent_2027-04"));
});

test("reminder schedule", () => {
  const due = cal(2027, 3, 5);
  assert.equal(reminderKind(due, cal(2027, 3, 2)), "due_soon");
  assert.equal(reminderKind(due, cal(2027, 3, 5)), "due_today");
  assert.equal(reminderKind(due, cal(2027, 3, 6)), "overdue_1");
  assert.equal(reminderKind(due, cal(2027, 3, 12)), "overdue_7");
  assert.equal(reminderKind(due, cal(2027, 3, 3)), null);
});

test("webhook signature verification", () => {
  const secret = "whsk_test_secret";
  const body = JSON.stringify({ hello: "world" });
  const t = String(Math.floor(Date.now() / 1000));
  const sig = createHmac("sha256", secret).update(`${t}.${body}`).digest("hex");
  assert.equal(verifyPaymongoSignature(`t=${t},te=${sig},li=`, body, secret), true);
  assert.equal(verifyPaymongoSignature(`t=${t},te=${sig},li=`, body + "x", secret), false);
  assert.equal(verifyPaymongoSignature(`t=${t},te=${sig},li=`, body, "other"), false);
  assert.equal(verifyPaymongoSignature(undefined, body, secret), false);
  // live signature does not satisfy test mode
  assert.equal(verifyPaymongoSignature(`t=${t},te=,li=${sig}`, body, secret), false);
  assert.equal(verifyPaymongoSignature(`t=${t},te=,li=${sig}`, body, secret, { live: true }), true);
  // stale timestamp
  const old = String(Math.floor(Date.now() / 1000) - 3600);
  const oldSig = createHmac("sha256", secret).update(`${old}.${body}`).digest("hex");
  assert.equal(verifyPaymongoSignature(`t=${old},te=${oldSig}`, body, secret), false);
});

test("checkout body carries the payment id and amount", () => {
  const b = buildCheckoutBody({
    amountCentavos: 1_030_000,
    name: "Rent",
    description: "d",
    paymentId: "L1_rent_2027-03",
    successUrl: "https://x/s",
    cancelUrl: "https://x/c",
  });
  assert.equal(b.data.attributes.line_items[0].amount, 1_030_000);
  assert.equal(b.data.attributes.line_items[0].currency, "PHP");
  assert.deepEqual(b.data.attributes.payment_method_types, ["gcash", "paymaya"]);
  assert.equal(b.data.attributes.metadata.paymentId, "L1_rent_2027-03");
});

test("paid webhook event parsing", () => {
  const body = {
    data: {
      attributes: {
        type: "checkout_session.payment.paid",
        data: {
          id: "cs_123",
          attributes: {
            metadata: { paymentId: "L1_rent_2027-03" },
            payments: [{ id: "pay_9", attributes: { source: { type: "gcash" } } }],
          },
        },
      },
    },
  };
  assert.deepEqual(parsePaidEvent(body), {
    paymentId: "L1_rent_2027-03",
    checkoutSessionId: "cs_123",
    paymongoPaymentId: "pay_9",
    method: "gcash",
  });
  assert.equal(parsePaidEvent({ data: { attributes: { type: "source.chargeable" } } }), null);
  assert.equal(parsePaidEvent(null), null);
});
