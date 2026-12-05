import { test } from "node:test";
import assert from "node:assert/strict";

import {
  bayesianRating,
  landlordTrust,
  plainAverage,
  ratingToPoints,
  tenantTrust,
  withinSla,
} from "../src/trust";

test("bayesian rating pulls small samples toward the prior", () => {
  assert.equal(bayesianRating([]), 3.5);
  // one 5-star review: (10.5 + 5) / 4
  assert.equal(bayesianRating([5]), 3.875);
  // many 5-star reviews converge on 5
  assert.ok(bayesianRating(Array(100).fill(5)) > 4.9);
  assert.ok(bayesianRating([1, 1, 1]) < 2.5);
});

test("rating to points", () => {
  assert.equal(ratingToPoints(1), 0);
  assert.equal(ratingToPoints(3), 50);
  assert.equal(ratingToPoints(5), 100);
  assert.equal(ratingToPoints(7), 100);
  assert.equal(ratingToPoints(0), 0);
});

test("plain average", () => {
  assert.equal(plainAverage([]), null);
  assert.equal(plainAverage([4, 5]), 4.5);
});

test("a brand-new unverified landlord gets a modest score, not zero", () => {
  const r = landlordTrust({ ratings: [], verified: false, slaShare: null, leaseCount: 0 });
  // rating 62.5*0.5 + 70*0.2 + 40*0.15 + 50*0.15 = 31.25+14+6+7.5 = 58.75
  assert.equal(r.score, 59);
  assert.equal(r.breakdown.verification, 40);
});

test("verified, well-reviewed, responsive landlord scores high", () => {
  const r = landlordTrust({ ratings: Array(20).fill(5), verified: true, slaShare: 1, leaseCount: 6 });
  assert.ok(r.score >= 90, `score was ${r.score}`);
});

test("poor reviews and slow repairs pull a landlord down", () => {
  const good = landlordTrust({ ratings: Array(10).fill(5), verified: true, slaShare: 1, leaseCount: 3 });
  const bad = landlordTrust({ ratings: Array(10).fill(1), verified: true, slaShare: 0.2, leaseCount: 3 });
  assert.ok(bad.score < good.score - 30);
});

test("experience is capped", () => {
  const a = landlordTrust({ ratings: [], verified: true, slaShare: null, leaseCount: 5 });
  const b = landlordTrust({ ratings: [], verified: true, slaShare: null, leaseCount: 50 });
  assert.equal(a.breakdown.experience, 100);
  assert.equal(b.breakdown.experience, 100);
});

test("tenant: late payers score lower than on-time payers", () => {
  const onTime = tenantTrust({ ratings: [5, 5], verified: true, onTimeShare: 1 });
  const late = tenantTrust({ ratings: [5, 5], verified: true, onTimeShare: 0.3 });
  assert.ok(onTime.score > late.score);
  assert.equal(onTime.breakdown.payments, 100);
});

test("tenant with no history is neutral", () => {
  const r = tenantTrust({ ratings: [], verified: false, onTimeShare: null });
  // 62.5*0.4 + 70*0.4 + 40*0.2 = 25+28+8 = 61
  assert.equal(r.score, 61);
});

test("scores always stay within 0..100", () => {
  for (const s of [0, 0.5, 1]) {
    const l = landlordTrust({ ratings: Array(50).fill(s === 0 ? 1 : 5), verified: s > 0, slaShare: s, leaseCount: 99 });
    const t = tenantTrust({ ratings: Array(50).fill(s === 0 ? 1 : 5), verified: s > 0, onTimeShare: s });
    for (const x of [l.score, t.score]) assert.ok(x >= 0 && x <= 100);
  }
});

test("SLA check uses the priority target", () => {
  const h = 3_600_000;
  assert.equal(withinSla("urgent", 0, 20 * h), true);
  assert.equal(withinSla("urgent", 0, 30 * h), false);
  assert.equal(withinSla("low", 0, 300 * h), true);
  assert.equal(withinSla("weird", 0, 160 * h), true); // falls back to medium (168h)
});
