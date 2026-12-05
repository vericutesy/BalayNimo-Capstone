import { test } from "node:test";
import assert from "node:assert/strict";

import {
  applicationNotes,
  leaseNotes,
  maintenanceCommentNote,
  maintenanceNotes,
  noteId,
  propertyNotes,
} from "../src/notifications";

const app = (extra: Record<string, unknown> = {}) => ({
  propertyTitle: "Sunny Condo", landlordId: "L", tenantId: "T", tenantName: "Tess",
  status: "submitted", visitStatus: "none", ...extra,
});

test("new application notifies the landlord only", () => {
  const n = applicationNotes("T_p", undefined, app());
  assert.equal(n.length, 1);
  assert.equal(n[0].userId, "L");
  assert.equal(n[0].route, "/applications/T_p");
});

test("application decisions go to the right person", () => {
  const approved = applicationNotes("T_p", app(), app({ status: "approved" }));
  assert.deepEqual(approved.map((x) => [x.userId, x.key]), [["T", "approved"]]);
  const withdrawn = applicationNotes("T_p", app(), app({ status: "withdrawn" }));
  assert.deepEqual(withdrawn.map((x) => [x.userId, x.key]), [["L", "withdrawn"]]);
  assert.equal(applicationNotes("T_p", app(), app()).length, 0);
});

test("visit flow notifies the other side", () => {
  const proposed = applicationNotes("T_p", app(), app({ visitStatus: "proposed" }));
  assert.deepEqual(proposed.map((x) => x.userId), ["T"]);
  const confirmed = applicationNotes("T_p", app({ visitStatus: "proposed" }), app({ visitStatus: "confirmed" }));
  assert.deepEqual(confirmed.map((x) => x.userId), ["L"]);
});

const lease = (extra: Record<string, unknown> = {}) => ({
  propertyTitle: "Sunny Condo", landlordId: "L", tenantId: "T", tenantName: "Tess",
  status: "pending_signature", landlordSignedAt: null, tenantSignedAt: null, ...extra,
});

test("lease creation asks the tenant to sign", () => {
  const n = leaseNotes("T_p", undefined, lease());
  assert.deepEqual(n.map((x) => [x.userId, x.key]), [["T", "created"]]);
});

test("first signature prompts the other party, second activates for both", () => {
  const first = leaseNotes("T_p", lease(), lease({ landlordSignedAt: 1 }));
  assert.deepEqual(first.map((x) => [x.userId, x.key]), [["T", "landlord_signed"]]);
  const second = leaseNotes("T_p",
    lease({ landlordSignedAt: 1 }),
    lease({ landlordSignedAt: 1, tenantSignedAt: 2, status: "active" }));
  assert.deepEqual(second.map((x) => x.key), ["active", "active"]);
  assert.deepEqual(new Set(second.map((x) => x.userId)), new Set(["L", "T"]));
});

test("termination request goes to the other party and the answer comes back", () => {
  const before = lease({ status: "active" });
  const requested = leaseNotes("T_p", before,
    lease({ status: "termination_requested", request: { by: "T", kind: "termination" } }));
  assert.deepEqual(requested.map((x) => [x.userId, x.key]), [["L", "termination_req"]]);
  const answered = leaseNotes("T_p",
    lease({ status: "termination_requested", request: { by: "T", kind: "termination" } }),
    lease({ status: "terminated", request: { by: "T", kind: "termination" } }));
  assert.deepEqual(answered.map((x) => [x.userId, x.key]), [["T", "request_answered"]]);
});

const mnt = (extra: Record<string, unknown> = {}) => ({
  title: "Leak", tenantName: "Tess", landlordId: "L", tenantId: "T", priority: "medium", status: "open", ...extra,
});

test("maintenance: new request, status updates, closure and reopen", () => {
  assert.deepEqual(maintenanceNotes("m", undefined, mnt()).map((x) => x.userId), ["L"]);
  assert.equal(maintenanceNotes("m", undefined, mnt({ priority: "urgent" }))[0].title, "Urgent maintenance request");
  const sched = maintenanceNotes("m", mnt(), mnt({ status: "scheduled" }));
  assert.deepEqual(sched.map((x) => [x.userId, x.key]), [["T", "status_scheduled"]]);
  const closed = maintenanceNotes("m", mnt({ status: "resolved" }), mnt({ status: "closed" }));
  assert.deepEqual(closed.map((x) => x.userId), ["L"]);
  const reopened = maintenanceNotes("m", mnt({ status: "resolved" }), mnt({ status: "open" }));
  assert.deepEqual(reopened.map((x) => x.key), ["reopened"]);
  assert.equal(maintenanceNotes("m", mnt(), mnt()).length, 0);
});

test("maintenance comment goes to the other party, never to a stranger", () => {
  assert.equal(maintenanceCommentNote("m", mnt(), "T", "Tess", "hello")?.userId, "L");
  assert.equal(maintenanceCommentNote("m", mnt(), "L", "Lan", "on it")?.userId, "T");
  assert.equal(maintenanceCommentNote("m", mnt(), "X", "Eve", "spam"), null);
  assert.equal(maintenanceCommentNote("m", mnt(), "T", "Tess", "x".repeat(300))?.body.length, 100);
});

test("property review notifies the landlord", () => {
  const p = (status: string) => ({ landlordId: "L", title: "Sunny Condo", status });
  assert.equal(propertyNotes("p", p("pending_review"), p("active"))[0].key, "approved");
  assert.equal(propertyNotes("p", p("pending_review"), p("rejected"))[0].key, "rejected");
  assert.equal(propertyNotes("p", p("active"), p("inactive")).length, 0);
  assert.equal(propertyNotes("p", undefined, p("draft")).length, 0);
});

test("notification ids are stable per change and unique across changes", () => {
  const note = applicationNotes("T_p", app(), app({ status: "approved" }))[0];
  assert.equal(noteId("app", "T_p", note, 100, "T-user-123"), noteId("app", "T_p", note, 100, "T-user-123"));
  assert.notEqual(noteId("app", "T_p", note, 100, "T-user-123"), noteId("app", "T_p", note, 101, "T-user-123"));
});
