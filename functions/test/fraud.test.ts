import { test } from "node:test";
import assert from "node:assert/strict";

import { assessListing, assessReports, levelFor, median, shouldWriteFlag } from "../src/fraud";

const base = {
  priceCentavos: 1_000_000,
  description: "Bright two-bedroom unit near the school and market.",
  comparablePrices: [900_000, 1_000_000, 1_100_000, 1_050_000],
  landlordListingsLast24h: 1,
  imageCount: 5,
};

const codes = (a: { signals: { code: string }[] }) => a.signals.map((s) => s.code);

test("median handles odd, even and empty lists", () => {
  assert.equal(median([]), null);
  assert.equal(median([3, 1, 2]), 2);
  assert.equal(median([4, 1, 2, 3]), 2.5);
});

test("a normal listing raises nothing", () => {
  const a = assessListing(base);
  assert.equal(a.score, 0);
  assert.equal(a.level, "low");
  assert.deepEqual(a.signals, []);
});

test("price far below the market median", () => {
  const a = assessListing({ ...base, priceCentavos: 300_000 });
  assert.deepEqual(codes(a), ["price_far_below_market"]);
  assert.equal(a.score, 40);
  assert.equal(a.level, "medium");
});

test("moderately cheap is a weaker signal", () => {
  const a = assessListing({ ...base, priceCentavos: 500_000 });
  assert.deepEqual(codes(a), ["price_below_market"]);
});

test("price check needs enough comparables", () => {
  const a = assessListing({ ...base, priceCentavos: 100_000, comparablePrices: [1_000_000, 1_000_000] });
  assert.equal(a.score, 0);
});

test("asking for money before a viewing is flagged", () => {
  const a = assessListing({ ...base, description: "Pay a reservation fee via GCash me first." });
  assert.ok(codes(a).includes("payment_outside_app"));
  assert.ok(a.score >= 35);
});

test("phone numbers, emails and chat apps in the description", () => {
  for (const d of [
    "Text me at 0917 123 4567",
    "call +63 917-123-4567",
    "mail owner@example.com",
    "add me on Viber",
  ]) {
    assert.ok(codes(assessListing({ ...base, description: d })).includes("contact_in_description"), d);
  }
});

test("bursts of new listings and thin photo sets", () => {
  const a = assessListing({ ...base, landlordListingsLast24h: 4, imageCount: 1 });
  assert.deepEqual(codes(a).sort(), ["few_photos", "listing_burst"]);
});

test("signals add up, capped at 100, and become high risk", () => {
  const a = assessListing({
    ...base,
    priceCentavos: 200_000,
    description: "Western Union deposit first. Viber 09171234567",
    landlordListingsLast24h: 5,
    imageCount: 0,
  });
  assert.ok(a.score >= 70 && a.score <= 100, `score ${a.score}`);
  assert.equal(a.level, "high");
});

test("repeat reports from different people raise a flag, one person spamming does not", () => {
  assert.equal(assessReports(["a", "a", "a", "a"]).score, 0);
  assert.equal(assessReports(["a", "b"]).score, 0);
  const three = assessReports(["a", "b", "c"]);
  assert.deepEqual(codes(three), ["multiple_reports"]);
  assert.equal(three.score, 75);
  assert.equal(three.level, "high");
  assert.equal(assessReports(Array.from({ length: 20 }, (_, i) => `u${i}`)).score, 100);
});

test("levels", () => {
  assert.equal(levelFor(39), "low");
  assert.equal(levelFor(40), "medium");
  assert.equal(levelFor(69), "medium");
  assert.equal(levelFor(70), "high");
});

test("flags are written once, refreshed when open, and only reopened on stronger evidence", () => {
  const strong = assessListing({ ...base, priceCentavos: 300_000, description: "reservation fee please" });
  const weak = assessListing(base);
  assert.equal(shouldWriteFlag(weak, null), false);
  assert.equal(shouldWriteFlag(strong, null), true);
  assert.equal(shouldWriteFlag(strong, { status: "open", score: strong.score }), false);
  assert.equal(shouldWriteFlag(strong, { status: "open", score: 10 }), true);
  assert.equal(shouldWriteFlag(strong, { status: "cleared", score: strong.score }), false);
  assert.equal(shouldWriteFlag(strong, { status: "cleared", score: strong.score - 5 }), true);
});
