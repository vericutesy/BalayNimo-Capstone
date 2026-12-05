import { test } from "node:test";
import assert from "node:assert/strict";

import { RequestLite, assess, decideAlert, levelFor, suggestedAction } from "../src/predictive";

const day = (y: number, m: number, d: number) => new Date(Date.UTC(y, m - 1, d));
const req = (
  created: Date,
  extra: Partial<RequestLite> = {},
  fixedAfterDays: number | null = 2,
): RequestLite => ({
  createdAt: created,
  resolvedAt: fixedAfterDays === null ? null : new Date(created.getTime() + fixedAfterDays * 86_400_000),
  priority: "medium",
  costCentavos: null,
  status: fixedAfterDays === null ? "open" : "closed",
  ...extra,
});

const today = day(2027, 6, 1);

test("no history means no risk", () => {
  const a = assess([], today);
  assert.equal(a.risk, 0);
  assert.equal(a.level, "low");
  assert.deepEqual(a.reasons, []);
});

test("a single old fixed report is low risk", () => {
  const a = assess([req(day(2027, 5, 10))], today);
  assert.equal(a.risk, 20);
  assert.equal(a.level, "low");
  assert.equal(a.requestsLast12Months, 1);
});

test("reports older than 24 months and cancelled ones are ignored", () => {
  const a = assess([req(day(2024, 1, 1)), req(day(2027, 5, 20), { status: "cancelled" })], today);
  assert.equal(a.risk, 0);
});

test("frequent recurring problem scores high with reasons", () => {
  const history = [
    req(day(2027, 1, 1)),
    req(day(2027, 3, 1)),
    req(day(2027, 4, 15), { priority: "high" }),
  ];
  const a = assess(history, today);
  // 3 reports (70) + repeat reports (30 cap: gaps after fix are <=60d twice) + 1/3 severe (5) ...
  assert.equal(a.level, "high");
  assert.ok(a.risk >= 70);
  assert.ok(a.reasons.some((r) => r.includes("3 reports")));
  assert.ok(a.reasons.some((r) => r.includes("repeat")));
  assert.ok(a.predictedNext instanceof Date);
});

test("repeat detection needs a fix followed quickly by a new report", () => {
  const slow = assess([req(day(2027, 1, 1)), req(day(2027, 5, 1))], today);
  assert.ok(!slow.reasons.some((r) => r.includes("repeat")));
  const quick = assess([req(day(2027, 4, 1)), req(day(2027, 4, 20))], today);
  assert.ok(quick.reasons.some((r) => r.includes("repeat")));
});

test("rising cost adds risk", () => {
  const base = [
    req(day(2026, 8, 1), { costCentavos: 100_000 }),
    req(day(2027, 1, 1), { costCentavos: 120_000 }),
  ];
  const withSpike = [...base, req(day(2027, 5, 1), { costCentavos: 400_000 })];
  const flat = [...base, req(day(2027, 5, 1), { costCentavos: 110_000 })];
  assert.ok(assess(withSpike, today).reasons.some((r) => r.includes("cost")));
  assert.ok(!assess(flat, today).reasons.some((r) => r.includes("cost")));
});

test("unresolved reports add risk", () => {
  const a = assess([req(day(2027, 5, 25), {}, null)], today);
  assert.equal(a.risk, 30); // 20 frequency + 10 unresolved
  assert.ok(a.reasons.some((r) => r.includes("unresolved")));
});

test("a lapsed pattern does not keep predicting", () => {
  // Reports ~every 30 days in 2026, nothing for 8 months.
  const history = [req(day(2026, 8, 1)), req(day(2026, 8, 31)), req(day(2026, 9, 30))];
  const a = assess(history, today);
  assert.ok(!a.reasons.some((r) => r.includes("next")));
});

test("risk is capped at 100", () => {
  const history = [
    req(day(2027, 2, 1), { priority: "urgent", costCentavos: 100_000 }),
    req(day(2027, 3, 1), { priority: "urgent", costCentavos: 100_000 }),
    req(day(2027, 4, 1), { priority: "urgent", costCentavos: 100_000 }),
    req(day(2027, 5, 1), { priority: "urgent", costCentavos: 900_000 }, null),
  ];
  assert.equal(assess(history, today).risk, 100);
});

test("levels", () => {
  assert.equal(levelFor(39), "low");
  assert.equal(levelFor(40), "medium");
  assert.equal(levelFor(69), "medium");
  assert.equal(levelFor(70), "high");
});

test("alert decisions", () => {
  assert.equal(decideAlert(null, 30), "keep");
  assert.equal(decideAlert({ status: "active", riskScore: 60 }, 30), "delete");
  assert.equal(decideAlert(null, 55), "create");
  assert.equal(decideAlert({ status: "active", riskScore: 55 }, 62), "update");
  assert.equal(decideAlert({ status: "dismissed", riskScore: 55 }, 60), "keep");
  assert.equal(decideAlert({ status: "dismissed", riskScore: 55 }, 70), "update");
  assert.equal(decideAlert({ status: "actioned", riskScore: 50 }, 50), "keep");
});

test("suggested actions exist for every category", () => {
  for (const c of ["plumbing", "electrical", "appliance", "structural", "pest", "other", "unknown"]) {
    assert.ok(suggestedAction(c).length > 10);
  }
});
