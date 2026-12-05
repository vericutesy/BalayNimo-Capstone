// Firestore + Storage rules tests. Run with `npm test` (needs Java + Firebase CLI).
// Uses the local emulator only: no real project, keys or credentials.
const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} = require('@firebase/rules-unit-testing');
const {
  doc, setDoc, getDoc, updateDoc, deleteDoc, serverTimestamp, collection, getDocs, query, where,
} = require('firebase/firestore');
const { ref, uploadBytes, getBytes, deleteObject } = require('firebase/storage');

let env;

const baseUser = (role, extra = {}) => ({
  role,
  email: `${role}@test.dev`,
  displayName: role,
  phoneNumber: '+639171234567',
  verificationStatus: 'unverified',
  accountStatus: 'active',
  ...extra,
});

const draftProperty = (landlordId, extra = {}) => ({
  landlordId,
  landlordName: 'L',
  landlordVerified: true,
  title: 'Cozy apartment',
  status: 'draft',
  verificationStatus: 'unverified',
  stats: { views: 0, favorites: 0, inquiries: 0, applications: 0 },
  images: [],
  ...extra,
});

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-balaynimo',
    firestore: { rules: fs.readFileSync('firestore.rules', 'utf8') },
    storage: { rules: fs.readFileSync('storage.rules', 'utf8') },
  });
});
after(async () => env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.clearStorage();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users/tenant1'), baseUser('tenant'));
    await setDoc(doc(db, 'users/land1'), baseUser('landlord', { verificationStatus: 'verified' }));
    await setDoc(doc(db, 'users/land2'), baseUser('landlord', { verificationStatus: 'unverified' }));
    await setDoc(doc(db, 'users/admin1'), baseUser('admin', { verificationStatus: 'verified' }));
  });
});

const as = (uid) => env.authenticatedContext(uid, { email: `${uid}@test.dev` });

// ---------------- users ----------------
test('user cannot self-promote to admin on register', async () => {
  const db = env.authenticatedContext('new1', { email: 'new1@test.dev' }).firestore();
  await assertFails(setDoc(doc(db, 'users/new1'), baseUser('admin', { email: 'new1@test.dev' })));
  await assertSucceeds(setDoc(doc(db, 'users/new1'), baseUser('tenant', { email: 'new1@test.dev' })));
});

test('user cannot change own role or verify self', async () => {
  const db = as('tenant1').firestore();
  await assertFails(updateDoc(doc(db, 'users/tenant1'), { role: 'admin' }));
  await assertFails(updateDoc(doc(db, 'users/tenant1'), { verificationStatus: 'verified' }));
  await assertSucceeds(updateDoc(doc(db, 'users/tenant1'), { displayName: 'New Name', updatedAt: serverTimestamp() }));
});

test('tenant can save matching preferences but not forge trustScore', async () => {
  const db = as('tenant1').firestore();
  await assertSucceeds(updateDoc(doc(db, 'users/tenant1'), {
    tenantProfile: { budgetMaxCentavos: 1500000, occupants: 2 },
    updatedAt: serverTimestamp(),
  }));
  await assertFails(updateDoc(doc(db, 'users/tenant1'), { trustScore: 100, updatedAt: serverTimestamp() }));
});

// ---------------- properties ----------------
test('only verified landlords can create draft listings', async () => {
  await assertSucceeds(setDoc(doc(as('land1').firestore(), 'properties/p1'), draftProperty('land1')));
  await assertFails(setDoc(doc(as('land2').firestore(), 'properties/p2'), draftProperty('land2')));
  await assertFails(setDoc(doc(as('tenant1').firestore(), 'properties/p3'), draftProperty('tenant1')));
});

test('landlord cannot create an already-active listing', async () => {
  await assertFails(setDoc(doc(as('land1').firestore(), 'properties/p1'), draftProperty('land1', { status: 'active' })));
});

test('landlord cannot publish or verify own listing', async () => {
  const db = as('land1').firestore();
  await assertSucceeds(setDoc(doc(db, 'properties/p1'), draftProperty('land1')));
  await assertFails(updateDoc(doc(db, 'properties/p1'), { status: 'active' }));
  await assertFails(updateDoc(doc(db, 'properties/p1'), { verificationStatus: 'verified' }));
  await assertSucceeds(updateDoc(doc(db, 'properties/p1'), { status: 'pending_review' }));
});

test('admin can approve; landlord can then toggle but not edit without review', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'properties/p1'), draftProperty('land1', { status: 'pending_review' }));
  });
  await assertSucceeds(updateDoc(doc(as('admin1').firestore(), 'properties/p1'), { status: 'active', verificationStatus: 'verified' }));
  const db = as('land1').firestore();
  await assertFails(updateDoc(doc(db, 'properties/p1'), { title: 'Sneaky edit' }));
  await assertSucceeds(updateDoc(doc(db, 'properties/p1'), { title: 'Edit', status: 'pending_review' }));
});

test('landlord can deactivate active listing and reactivate if verified', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'properties/p1'), draftProperty('land1', { status: 'active', verificationStatus: 'verified' }));
  });
  const db = as('land1').firestore();
  await assertSucceeds(updateDoc(doc(db, 'properties/p1'), { status: 'inactive' }));
  await assertSucceeds(updateDoc(doc(db, 'properties/p1'), { status: 'active' }));
});

test('other landlord cannot modify or delete', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'properties/p1'), draftProperty('land1'));
  });
  const db = as('land2').firestore();
  await assertFails(updateDoc(doc(db, 'properties/p1'), { title: 'x' }));
  await assertFails(deleteDoc(doc(db, 'properties/p1')));
});

test('only drafts can be deleted by the owner', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'properties/d1'), draftProperty('land1'));
    await setDoc(doc(ctx.firestore(), 'properties/a1'), draftProperty('land1', { status: 'active' }));
  });
  const db = as('land1').firestore();
  await assertSucceeds(deleteDoc(doc(db, 'properties/d1')));
  await assertFails(deleteDoc(doc(db, 'properties/a1')));
});

test('tenants see only active listings', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'properties/d1'), draftProperty('land1'));
    await setDoc(doc(ctx.firestore(), 'properties/a1'), draftProperty('land1', { status: 'active' }));
  });
  const db = as('tenant1').firestore();
  await assertFails(getDoc(doc(db, 'properties/d1')));
  await assertSucceeds(getDoc(doc(db, 'properties/a1')));
  await assertSucceeds(getDocs(query(collection(db, 'properties'), where('status', '==', 'active'))));
  await assertFails(getDocs(collection(db, 'properties')));
});

// ---------------- storage ----------------
test('only the owning landlord uploads listing photos', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'properties/p1'), draftProperty('land1'));
  });
  const bytes = new Uint8Array([1, 2, 3]);
  const meta = { contentType: 'image/jpeg' };
  const owner = as('land1').storage();
  const other = as('land2').storage();
  await assertSucceeds(uploadBytes(ref(owner, 'properties/p1/images/a.jpg'), bytes, meta));
  await assertFails(uploadBytes(ref(other, 'properties/p1/images/b.jpg'), bytes, meta));
  await assertFails(uploadBytes(ref(owner, 'properties/p1/images/c.txt'), bytes, { contentType: 'text/plain' }));
  await assertSucceeds(getBytes(ref(as('tenant1').storage(), 'properties/p1/images/a.jpg')));
  await assertFails(deleteObject(ref(other, 'properties/p1/images/a.jpg')));
  await assertSucceeds(deleteObject(ref(owner, 'properties/p1/images/a.jpg')));
});

test('KYC files are private to owner and admin', async () => {
  const bytes = new Uint8Array([1]);
  const meta = { contentType: 'image/jpeg' };
  await assertSucceeds(uploadBytes(ref(as('tenant1').storage(), 'kyc/tenant1/government_id.jpg'), bytes, meta));
  await assertFails(uploadBytes(ref(as('land1').storage(), 'kyc/tenant1/x.jpg'), bytes, meta));
  await assertFails(getBytes(ref(as('land1').storage(), 'kyc/tenant1/government_id.jpg')));
  await assertSucceeds(getBytes(ref(as('admin1').storage(), 'kyc/tenant1/government_id.jpg')));
});

// ---------------- panorama ----------------
test('only the owner edits panorama scenes; tenants read them on active listings only', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'properties/live'), draftProperty('land1', { status: 'active', verificationStatus: 'verified' }));
    await setDoc(doc(db, 'properties/hidden'), draftProperty('land1'));
    await setDoc(doc(db, 'properties/live/panorama_scenes/s1'), { title: 'Living' });
    await setDoc(doc(db, 'properties/hidden/panorama_scenes/s1'), { title: 'Living' });
  });
  const owner = as('land1').firestore();
  await assertSucceeds(setDoc(doc(owner, 'properties/live/panorama_scenes/s2'), { title: 'Kitchen' }));
  await assertFails(setDoc(doc(as('land2').firestore(), 'properties/live/panorama_scenes/s3'), { title: 'x' }));
  await assertFails(setDoc(doc(as('tenant1').firestore(), 'properties/live/panorama_scenes/s3'), { title: 'x' }));
  const tenant = as('tenant1').firestore();
  await assertSucceeds(getDoc(doc(tenant, 'properties/live/panorama_scenes/s1')));
  await assertFails(getDoc(doc(tenant, 'properties/hidden/panorama_scenes/s1')));
});

test('owner can update panorama counters on a live listing but not other fields', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'properties/live'), draftProperty('land1', { status: 'active', verificationStatus: 'verified' }));
  });
  const db = as('land1').firestore();
  await assertSucceeds(updateDoc(doc(db, 'properties/live'), { hasPanorama: true, panoramaSceneCount: 2, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(db, 'properties/live'), { hasPanorama: true, title: 'sneaky' }));
});

test('panorama files: owner uploads, signed-in read, big limit', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'properties/p1'), draftProperty('land1'));
  });
  const bytes = new Uint8Array([1, 2, 3]);
  const meta = { contentType: 'image/jpeg' };
  await assertSucceeds(uploadBytes(ref(as('land1').storage(), 'properties/p1/panoramas/s1.jpg'), bytes, meta));
  await assertFails(uploadBytes(ref(as('land2').storage(), 'properties/p1/panoramas/s2.jpg'), bytes, meta));
  await assertSucceeds(getBytes(ref(as('tenant1').storage(), 'properties/p1/panoramas/s1.jpg')));
});

// ---------------- favorites ----------------
test('tenants manage only their own favorites with the deterministic id', async () => {
  const db = as('tenant1').firestore();
  const fav = (uid, pid) => ({ userId: uid, propertyId: pid, propertySnapshot: { title: 'x' }, createdAt: serverTimestamp() });
  await assertSucceeds(setDoc(doc(db, 'favorites/tenant1_p1'), fav('tenant1', 'p1')));
  await assertFails(setDoc(doc(db, 'favorites/random-id'), fav('tenant1', 'p2')));        // wrong id
  await assertFails(setDoc(doc(db, 'favorites/tenant1_p3'), fav('someone-else', 'p3')));   // wrong owner
  await assertFails(setDoc(doc(db, 'favorites/tenant1_p4'), { ...fav('tenant1', 'p4'), extra: 1 })); // extra field
  await assertSucceeds(getDoc(doc(db, 'favorites/tenant1_p1')));
  await assertSucceeds(getDocs(query(collection(db, 'favorites'), where('userId', '==', 'tenant1'))));
  await assertFails(getDoc(doc(as('land1').firestore(), 'favorites/tenant1_p1')));
  await assertFails(deleteDoc(doc(as('land1').firestore(), 'favorites/tenant1_p1')));
  await assertSucceeds(deleteDoc(doc(db, 'favorites/tenant1_p1')));
});

test('landlords cannot create favorites', async () => {
  await assertFails(setDoc(doc(as('land1').firestore(), 'favorites/land1_p1'),
    { userId: 'land1', propertyId: 'p1', propertySnapshot: {}, createdAt: serverTimestamp() }));
});


// ---------------- applications and leases (Phase 8) ----------------
const seedApplicationWorld = async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users/tenant1'), baseUser('tenant', { verificationStatus: 'verified' }));
    await setDoc(doc(db, 'users/tenant2'), baseUser('tenant', { verificationStatus: 'verified' }));
    await setDoc(doc(db, 'properties/p1'), draftProperty('land1', { status: 'active', verificationStatus: 'verified' }));
    await setDoc(doc(db, 'properties/p2'), draftProperty('land1', { status: 'draft' }));
  });
};

const newApplication = (tenantId, propertyId, extra = {}) => ({
  propertyId,
  landlordId: 'land1',
  tenantId,
  tenantName: 'T',
  status: 'submitted',
  visitStatus: 'none',
  message: 'hello',
  createdAt: serverTimestamp(),
  updatedAt: serverTimestamp(),
  ...extra,
});

test('verified tenant can apply once to an active listing, as themselves', async () => {
  await seedApplicationWorld();
  const db = as('tenant1').firestore();
  await assertSucceeds(setDoc(doc(db, 'applications/tenant1_p1'), newApplication('tenant1', 'p1')));
  // wrong id, wrong tenant, inactive listing, forged status
  await assertFails(setDoc(doc(db, 'applications/other_p1'), newApplication('tenant1', 'p1')));
  await assertFails(setDoc(doc(as('tenant2').firestore(), 'applications/tenant1_p1'), newApplication('tenant1', 'p1')));
  await assertFails(setDoc(doc(db, 'applications/tenant1_p2'), newApplication('tenant1', 'p2')));
  await assertFails(setDoc(doc(db, 'applications/tenant1_p1'), newApplication('tenant1', 'p1', { status: 'approved' })));
});

test('unverified tenants and landlords cannot apply', async () => {
  await seedApplicationWorld();
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/tenant3'), baseUser('tenant'));
  });
  await assertFails(setDoc(doc(as('tenant3').firestore(), 'applications/tenant3_p1'), newApplication('tenant3', 'p1')));
  await assertFails(setDoc(doc(as('land1').firestore(), 'applications/land1_p1'), newApplication('land1', 'p1')));
});

test('only the two parties can read an application', async () => {
  await seedApplicationWorld();
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'applications/tenant1_p1'), newApplication('tenant1', 'p1'));
  });
  await assertSucceeds(getDoc(doc(as('tenant1').firestore(), 'applications/tenant1_p1')));
  await assertSucceeds(getDoc(doc(as('land1').firestore(), 'applications/tenant1_p1')));
  await assertFails(getDoc(doc(as('tenant2').firestore(), 'applications/tenant1_p1')));
});

test('landlord decides, tenant cannot self-approve, visit flow works', async () => {
  await seedApplicationWorld();
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'applications/tenant1_p1'), newApplication('tenant1', 'p1'));
  });
  const ref1 = (uid) => doc(as(uid).firestore(), 'applications/tenant1_p1');
  await assertFails(updateDoc(ref1('tenant1'), { status: 'approved', updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(ref1('land1'), { visitStatus: 'proposed', visitAt: new Date(Date.now() + 86400000), updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(ref1('tenant1'), { visitStatus: 'confirmed', updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(ref1('land1'), { status: 'under_review', updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(ref1('land1'), { status: 'approved', updatedAt: serverTimestamp() }));
  // landlord cannot skip straight back to submitted; tenant can withdraw
  await assertFails(updateDoc(ref1('land1'), { status: 'submitted', updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(ref1('tenant1'), { status: 'withdrawn', updatedAt: serverTimestamp() }));
});

const seedApprovedApplication = async () => {
  await seedApplicationWorld();
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'applications/tenant1_p1'), newApplication('tenant1', 'p1', { status: 'approved' }));
  });
};

const newLease = (extra = {}) => ({
  propertyId: 'p1',
  landlordId: 'land1',
  tenantId: 'tenant1',
  rentCentavos: 1000000,
  paymentDueDay: 5,
  status: 'pending_signature',
  landlordSignedAt: null,
  tenantSignedAt: null,
  createdAt: serverTimestamp(),
  updatedAt: serverTimestamp(),
  ...extra,
});

test('lease can only be created from an approved application by its landlord, atomically marking it leased', async () => {
  await seedApprovedApplication();
  const db = as('land1').firestore();
  await assertFails(setDoc(doc(db, 'leases/wrong'), newLease()));
  await assertFails(setDoc(doc(as('tenant1').firestore(), 'leases/tenant1_p1'), newLease()));
  const { writeBatch } = require('firebase/firestore');
  const b = writeBatch(db);
  b.set(doc(db, 'leases/tenant1_p1'), newLease());
  b.update(doc(db, 'applications/tenant1_p1'), { status: 'leased', updatedAt: serverTimestamp() });
  await assertSucceeds(b.commit());
});

test('leasing without a lease document is rejected', async () => {
  await seedApprovedApplication();
  await assertFails(updateDoc(doc(as('land1').firestore(), 'applications/tenant1_p1'),
    { status: 'leased', updatedAt: serverTimestamp() }));
});

const seedLease = async (extra = {}) => {
  await seedApprovedApplication();
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'leases/tenant1_p1'), newLease(extra));
  });
};

test('lease activates only after both parties sign, each signing only for themselves', async () => {
  await seedLease();
  const l = (uid) => doc(as(uid).firestore(), 'leases/tenant1_p1');
  await assertFails(updateDoc(l('tenant1'), { landlordSignedAt: serverTimestamp(), status: 'active', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(l('tenant1'), { tenantSignedAt: serverTimestamp(), status: 'active', updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(l('tenant1'), { tenantSignedAt: serverTimestamp(), status: 'pending_signature', updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(l('land1'), { landlordSignedAt: serverTimestamp(), status: 'active', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(l('tenant2'), { status: 'terminated', updatedAt: serverTimestamp() }));
});

test('termination request must be answered by the other party', async () => {
  await seedLease({ status: 'active', landlordSignedAt: new Date(), tenantSignedAt: new Date() });
  const l = (uid) => doc(as(uid).firestore(), 'leases/tenant1_p1');
  await assertSucceeds(updateDoc(l('tenant1'), {
    status: 'termination_requested',
    request: { kind: 'termination', by: 'tenant1', reason: 'moving' },
    updatedAt: serverTimestamp(),
  }));
  await assertFails(updateDoc(l('tenant1'), { status: 'terminated', updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(l('land1'), { status: 'terminated', updatedAt: serverTimestamp() }));
});

test('only parties read leases and inspections; the other party acknowledges', async () => {
  await seedLease({ status: 'active', landlordSignedAt: new Date(), tenantSignedAt: new Date() });
  await assertSucceeds(getDoc(doc(as('tenant1').firestore(), 'leases/tenant1_p1')));
  await assertFails(getDoc(doc(as('tenant2').firestore(), 'leases/tenant1_p1')));
  const insp = doc(as('tenant1').firestore(), 'leases/tenant1_p1/inspections/i1');
  await assertSucceeds(setDoc(insp, { type: 'move_in', items: [{ area: 'Kitchen', condition: 'good', notes: '' }], createdBy: 'tenant1', acknowledgedBy: null }));
  await assertFails(updateDoc(insp, { acknowledgedBy: 'tenant1' }));
  await assertSucceeds(updateDoc(doc(as('land1').firestore(), 'leases/tenant1_p1/inspections/i1'), { acknowledgedBy: 'land1' }));
  await assertFails(getDoc(doc(as('tenant2').firestore(), 'leases/tenant1_p1/inspections/i1')));
});

// ---------------- payments and notifications (Phase 9) ----------------
test('clients can never write payments; only the two parties read them', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'payments/L1_rent_2027-03'),
      { leaseId: 'L1', tenantId: 'tenant1', landlordId: 'land1', status: 'pending', amountCentavos: 1000000 });
  });
  const p = (uid) => doc(as(uid).firestore(), 'payments/L1_rent_2027-03');
  await assertSucceeds(getDoc(p('tenant1')));
  await assertSucceeds(getDoc(p('land1')));
  await assertFails(getDoc(p('land2')));
  // a tenant cannot mark their own payment paid, nor create one
  await assertFails(updateDoc(p('tenant1'), { status: 'paid' }));
  await assertFails(updateDoc(p('land1'), { status: 'paid' }));
  await assertFails(setDoc(doc(as('tenant1').firestore(), 'payments/new'),
    { leaseId: 'L1', tenantId: 'tenant1', landlordId: 'land1', status: 'paid' }));
});

test('payments list query is limited to the caller', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'payments/a'), { leaseId: 'L1', tenantId: 'tenant1', landlordId: 'land1', status: 'paid' });
    await setDoc(doc(db, 'payments/b'), { leaseId: 'L2', tenantId: 'tenant2', landlordId: 'land1', status: 'paid' });
  });
  const db = as('tenant1').firestore();
  await assertSucceeds(getDocs(query(collection(db, 'payments'), where('tenantId', '==', 'tenant1'))));
  await assertFails(getDocs(query(collection(db, 'payments'), where('tenantId', '==', 'tenant2'))));
});

test('notifications: owner reads, marks read and deletes; nobody creates from the client', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'notifications/n1'), { userId: 'tenant1', title: 't', read: false });
  });
  const n = (uid) => doc(as(uid).firestore(), 'notifications/n1');
  await assertSucceeds(getDoc(n('tenant1')));
  await assertFails(getDoc(n('land1')));
  await assertFails(updateDoc(n('tenant1'), { title: 'edited' }));
  await assertFails(updateDoc(n('land1'), { read: true }));
  await assertSucceeds(updateDoc(n('tenant1'), { read: true }));
  await assertFails(setDoc(doc(as('tenant1').firestore(), 'notifications/n2'), { userId: 'tenant1', title: 'x', read: false }));
  await assertSucceeds(deleteDoc(n('tenant1')));
});

// ---------------- maintenance (Phase 10) ----------------
const seedMaintenanceWorld = async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users/tenant1'), baseUser('tenant', { verificationStatus: 'verified' }));
    await setDoc(doc(db, 'leases/tenant1_p1'), {
      propertyId: 'p1', landlordId: 'land1', tenantId: 'tenant1', status: 'active',
    });
    await setDoc(doc(db, 'leases/tenant1_p9'), {
      propertyId: 'p9', landlordId: 'land1', tenantId: 'tenant1', status: 'pending_signature',
    });
  });
};

const newRequest = (extra = {}) => ({
  leaseId: 'tenant1_p1', propertyId: 'p1', landlordId: 'land1', tenantId: 'tenant1', tenantName: 'T',
  category: 'plumbing', priority: 'medium', title: 'Leak', description: 'Sink leaks',
  photos: [], status: 'open', createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
  ...extra,
});

test('tenant of an active lease can report an issue; others cannot', async () => {
  await seedMaintenanceWorld();
  const db = as('tenant1').firestore();
  await assertSucceeds(setDoc(doc(db, 'maintenance_requests/m1'), newRequest()));
  // lease not active, wrong landlord, forged status, too many photos
  await assertFails(setDoc(doc(db, 'maintenance_requests/m2'), newRequest({ leaseId: 'tenant1_p9', propertyId: 'p9' })));
  await assertFails(setDoc(doc(db, 'maintenance_requests/m3'), newRequest({ landlordId: 'land2' })));
  await assertFails(setDoc(doc(db, 'maintenance_requests/m4'), newRequest({ status: 'resolved' })));
  await assertFails(setDoc(doc(db, 'maintenance_requests/m5'), newRequest({ photos: [1, 2, 3, 4, 5] })));
  await assertFails(setDoc(doc(as('land1').firestore(), 'maintenance_requests/m6'), newRequest()));
});

test('maintenance status flow: landlord progresses, tenant confirms or reopens', async () => {
  await seedMaintenanceWorld();
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'maintenance_requests/m1'), newRequest());
  });
  const m = (uid) => doc(as(uid).firestore(), 'maintenance_requests/m1');
  await assertFails(updateDoc(m('tenant1'), { status: 'resolved', updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(m('land1'), { status: 'scheduled', scheduledAt: new Date(Date.now() + 86400000), updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(m('land1'), { status: 'acknowledged', updatedAt: serverTimestamp() })); // backwards
  await assertSucceeds(updateDoc(m('land1'), { status: 'resolved', resolutionNotes: 'fixed', costCentavos: 50000, resolvedAt: serverTimestamp(), updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(m('tenant1'), { costCentavos: 0, updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(m('tenant1'), { status: 'closed', updatedAt: serverTimestamp() }));
});

test('maintenance thread: only the two parties read and post, as themselves', async () => {
  await seedMaintenanceWorld();
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'maintenance_requests/m1'), newRequest());
  });
  const u = (uid, id) => doc(as(uid).firestore(), `maintenance_requests/m1/updates/${id}`);
  await assertSucceeds(setDoc(u('land1', 'u1'), { authorId: 'land1', authorName: 'L', text: 'On my way', createdAt: serverTimestamp() }));
  await assertFails(setDoc(u('land1', 'u2'), { authorId: 'tenant1', authorName: 'L', text: 'spoof', createdAt: serverTimestamp() }));
  await assertFails(setDoc(u('land2', 'u3'), { authorId: 'land2', authorName: 'X', text: 'hi', createdAt: serverTimestamp() }));
  await assertSucceeds(getDoc(u('tenant1', 'u1')));
  await assertFails(getDoc(u('land2', 'u1')));
  await assertFails(updateDoc(u('land1', 'u1'), { text: 'edited' }));
});

// ---------------- predictive maintenance (Phase 11) ----------------
test('landlord can opt in to predictive maintenance but not forge a trust score', async () => {
  const db = as('land1').firestore();
  await assertSucceeds(updateDoc(doc(db, 'users/land1'), { 'settings.predictiveMaintenance': true, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(db, 'users/land1'), { trustScore: 100, updatedAt: serverTimestamp() }));
});

test('alerts: landlord reads own, can only change status, cannot create or edit the score', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'maintenance_alerts/p1_plumbing'),
      { landlordId: 'land1', propertyId: 'p1', category: 'plumbing', riskScore: 80, status: 'active' });
  });
  const a = (uid) => doc(as(uid).firestore(), 'maintenance_alerts/p1_plumbing');
  await assertSucceeds(getDoc(a('land1')));
  await assertFails(getDoc(a('tenant1')));
  await assertSucceeds(updateDoc(a('land1'), { status: 'dismissed', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(a('land1'), { riskScore: 0, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(a('land1'), { status: 'deleted', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(a('tenant1'), { status: 'dismissed', updatedAt: serverTimestamp() }));
  await assertFails(setDoc(doc(as('land1').firestore(), 'maintenance_alerts/new'), { landlordId: 'land1', status: 'active' }));
  await assertFails(deleteDoc(a('land1')));
});

// ---------------- chat, push tokens (Phase 12) ----------------
const seedChatWorld = async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'properties/p1'), draftProperty('land1', { status: 'active', verificationStatus: 'verified' }));
    await setDoc(doc(db, 'properties/p2'), draftProperty('land1', { status: 'draft' }));
  });
};
const newConv = (tenantId, propertyId, extra = {}) => ({
  tenantId, landlordId: 'land1', participants: [tenantId, 'land1'], propertyId, propertyTitle: 'Cozy',
  names: { [tenantId]: 'T', land1: 'L' }, lastMessage: '', lastRead: {}, createdAt: serverTimestamp(), ...extra,
});

test('tenant can start a chat about an active listing, only as themselves', async () => {
  await seedChatWorld();
  const db = as('tenant1').firestore();
  await assertSucceeds(setDoc(doc(db, 'conversations/tenant1_p1'), newConv('tenant1', 'p1')));
  await assertFails(setDoc(doc(db, 'conversations/tenant1_p2'), newConv('tenant1', 'p2'))); // draft listing
  await assertFails(setDoc(doc(db, 'conversations/other_p1'), newConv('tenant1', 'p1'))); // wrong id
  await assertFails(setDoc(doc(db, 'conversations/tenant1_p1'), newConv('tenant1', 'p1', { landlordId: 'land2', participants: ['tenant1', 'land2'] })));
});

test('landlord can only start a chat with someone who applied', async () => {
  await seedChatWorld();
  const l = as('land1').firestore();
  await assertFails(setDoc(doc(l, 'conversations/tenant1_p1'), newConv('tenant1', 'p1')));
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'applications/tenant1_p1'), { landlordId: 'land1', tenantId: 'tenant1', status: 'submitted' });
  });
  await assertSucceeds(setDoc(doc(l, 'conversations/tenant1_p1'), newConv('tenant1', 'p1')));
});

test('messages: participants read and send as themselves; outsiders cannot; no edits', async () => {
  await seedChatWorld();
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'conversations/tenant1_p1'), newConv('tenant1', 'p1'));
  });
  const m = (uid, id) => doc(as(uid).firestore(), `conversations/tenant1_p1/messages/${id}`);
  await assertSucceeds(setDoc(m('tenant1', 'a'), { senderId: 'tenant1', text: 'Hi', createdAt: serverTimestamp() }));
  await assertFails(setDoc(m('tenant1', 'b'), { senderId: 'land1', text: 'spoof', createdAt: serverTimestamp() }));
  await assertFails(setDoc(m('land2', 'c'), { senderId: 'land2', text: 'intruder', createdAt: serverTimestamp() }));
  await assertFails(setDoc(m('tenant1', 'd'), { senderId: 'tenant1', text: '', createdAt: serverTimestamp() }));
  await assertSucceeds(getDoc(m('land1', 'a')));
  await assertFails(getDoc(m('land2', 'a')));
  await assertFails(updateDoc(m('tenant1', 'a'), { text: 'edited' }));
  await assertFails(deleteDoc(m('tenant1', 'a')));
});

test('conversation update: summary and only my own read marker', async () => {
  await seedChatWorld();
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'conversations/tenant1_p1'), newConv('tenant1', 'p1'));
  });
  const c = (uid) => doc(as(uid).firestore(), 'conversations/tenant1_p1');
  await assertSucceeds(updateDoc(c('tenant1'), { lastMessage: 'Hi', lastMessageAt: serverTimestamp(), lastSenderId: 'tenant1', 'lastRead.tenant1': serverTimestamp() }));
  await assertFails(updateDoc(c('tenant1'), { 'lastRead.land1': serverTimestamp() })); // someone else's marker
  await assertFails(updateDoc(c('tenant1'), { participants: ['tenant1', 'land2'] }));
  await assertFails(updateDoc(c('land2'), { lastMessage: 'x' }));
  await assertFails(getDoc(c('land2')));
});

test('users manage only their own push tokens', async () => {
  const mine = doc(as('tenant1').firestore(), 'users/tenant1/fcm_tokens/tok1');
  await assertSucceeds(setDoc(mine, { platform: 'android', updatedAt: serverTimestamp() }));
  await assertSucceeds(getDoc(mine));
  await assertFails(setDoc(doc(as('land1').firestore(), 'users/tenant1/fcm_tokens/tok2'), { platform: 'android' }));
  await assertFails(getDoc(doc(as('land1').firestore(), 'users/tenant1/fcm_tokens/tok1')));
});

// ---------- Phase 13: reviews ----------
const DAY = 86400000;
const seedReviewLease = async (status = 'active', startedDaysAgo = 40) => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'leases/tenant1_p1'), newLease({
      status,
      startDate: new Date(Date.now() - startedDaysAgo * DAY),
      endDate: new Date(Date.now() + 300 * DAY),
    }));
  });
};
const newReview = (reviewer, extra = {}) => ({
  leaseId: 'tenant1_p1',
  propertyId: 'p1',
  propertyTitle: 'Sunny Condo',
  reviewerId: reviewer,
  reviewerName: reviewer,
  revieweeId: reviewer === 'tenant1' ? 'land1' : 'tenant1',
  revieweeRole: reviewer === 'tenant1' ? 'landlord' : 'tenant',
  rating: 5,
  comment: 'Great',
  hidden: false,
  appeal: null,
  createdAt: serverTimestamp(),
  ...extra,
});
const reviewDoc = (uid, id) => doc(as(uid).firestore(), `reviews/${id}`);

test('either party reviews the other once a lease has run 30 days, as themselves', async () => {
  await seedReviewLease();
  await assertSucceeds(setDoc(reviewDoc('tenant1', 'tenant1_p1_tenant1'), newReview('tenant1')));
  await assertSucceeds(setDoc(reviewDoc('land1', 'tenant1_p1_land1'), newReview('land1')));
  // wrong id, wrong reviewer, wrong target, outsider
  await assertFails(setDoc(reviewDoc('land2', 'tenant1_p1_land1'), newReview('land1')));
  await assertFails(setDoc(reviewDoc('land2', 'tenant1_p1_land2'), newReview('land2')));
  await assertFails(setDoc(reviewDoc('tenant1', 'tenant1_p1_tenant1'), newReview('tenant1')), 'no second write');
});

test('reviews reject bad ratings, forged fields and reviewing yourself', async () => {
  await seedReviewLease();
  const id = 'tenant1_p1_tenant1';
  await assertFails(setDoc(reviewDoc('tenant1', id), newReview('tenant1', { rating: 0 })));
  await assertFails(setDoc(reviewDoc('tenant1', id), newReview('tenant1', { rating: 6 })));
  await assertFails(setDoc(reviewDoc('tenant1', id), newReview('tenant1', { rating: 4.5 })));
  await assertFails(setDoc(reviewDoc('tenant1', id), newReview('tenant1', { hidden: true })));
  await assertFails(setDoc(reviewDoc('tenant1', id), newReview('tenant1', { revieweeId: 'tenant1', revieweeRole: 'tenant' })));
  await assertFails(setDoc(reviewDoc('tenant1', id), newReview('tenant1', { trustBoost: 99 })));
  await assertFails(setDoc(reviewDoc('tenant1', id), newReview('tenant1', { comment: 'x'.repeat(1001) })));
  await assertSucceeds(setDoc(reviewDoc('tenant1', id), newReview('tenant1', { rating: 1 })));
});

test('too-early and unsigned leases cannot be reviewed; ended ones can', async () => {
  await seedReviewLease('active', 5);
  await assertFails(setDoc(reviewDoc('tenant1', 'tenant1_p1_tenant1'), newReview('tenant1')));
  await seedReviewLease('pending_signature', 90);
  await assertFails(setDoc(reviewDoc('tenant1', 'tenant1_p1_tenant1'), newReview('tenant1')));
  await seedReviewLease('terminated', 5);
  await assertSucceeds(setDoc(reviewDoc('tenant1', 'tenant1_p1_tenant1'), newReview('tenant1')));
});

test('reviews are immutable; only the reviewee may appeal, once', async () => {
  await seedReviewLease();
  await assertSucceeds(setDoc(reviewDoc('tenant1', 'tenant1_p1_tenant1'), newReview('tenant1', { rating: 1 })));
  const asLand = reviewDoc('land1', 'tenant1_p1_tenant1');
  const asTenant = reviewDoc('tenant1', 'tenant1_p1_tenant1');
  await assertFails(updateDoc(asTenant, { rating: 5, updatedAt: serverTimestamp() }));
  await assertFails(deleteDoc(asTenant));
  await assertFails(updateDoc(asTenant, { appeal: { status: 'open', reason: 'I am the reviewer', at: serverTimestamp() }, updatedAt: serverTimestamp() }));
  const appeal = { status: 'open', reason: 'This review is inaccurate.', at: serverTimestamp() };
  await assertFails(updateDoc(asLand, { appeal: { ...appeal, status: 'upheld' }, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(asLand, { appeal: { ...appeal, reason: 'short' }, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(asLand, { appeal, hidden: true, updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(asLand, { appeal, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(asLand, { appeal, updatedAt: serverTimestamp() }), 'second appeal');
  // admin resolves
  const adminRef = reviewDoc('admin1', 'tenant1_p1_tenant1');
  const resolved = (extra = {}) => ({
    'appeal.status': 'upheld', 'appeal.resolvedBy': 'admin1', 'appeal.resolvedAt': serverTimestamp(),
    hidden: true, updatedAt: serverTimestamp(), ...extra,
  });
  await assertFails(updateDoc(adminRef, resolved({ rating: 5 })), 'admin cannot rewrite the rating');
  await assertFails(updateDoc(adminRef, resolved({ hidden: false })), 'upheld must hide');
  await assertFails(updateDoc(reviewDoc('land1', 'tenant1_p1_tenant1'), resolved({ 'appeal.resolvedBy': 'land1' })), 'not an admin');
  await assertSucceeds(updateDoc(adminRef, resolved()));
  await assertFails(updateDoc(adminRef, resolved()), 'already settled');
});

test('review reads: landlord reviews are public unless hidden; tenant reviews stay private', async () => {
  await seedReviewLease();
  await assertSucceeds(setDoc(reviewDoc('tenant1', 'tenant1_p1_tenant1'), newReview('tenant1')));
  await assertSucceeds(setDoc(reviewDoc('land1', 'tenant1_p1_land1'), newReview('land1')));
  const reviews = collection(as('land2').firestore(), 'reviews');
  await assertSucceeds(getDocs(query(reviews, where('revieweeId', '==', 'land1'),
    where('revieweeRole', '==', 'landlord'), where('hidden', '==', false))));
  await assertFails(getDocs(query(reviews, where('revieweeId', '==', 'land1'))));
  await assertFails(getDoc(reviewDoc('land2', 'tenant1_p1_land1')));
  await assertSucceeds(getDoc(reviewDoc('tenant1', 'tenant1_p1_land1')));
  // a missing review of mine reads as "not found", not as an error
  await assertSucceeds(getDoc(reviewDoc('land2', 'tenant1_p1_land2')));
  await assertFails(getDoc(reviewDoc('land2', 'tenant1_p1_tenant1x')));
});

test('landlords cannot forge landlordTrustScore on listings', async () => {
  await assertFails(setDoc(doc(as('land1').firestore(), 'properties/pz'),
    draftProperty('land1', { landlordTrustScore: 100 })));
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'properties/pz'), draftProperty('land1'));
  });
  await assertFails(updateDoc(doc(as('land1').firestore(), 'properties/pz'),
    { landlordTrustScore: 100, updatedAt: serverTimestamp() }));
});


// ---------- Phase 15: reports, fraud flags ----------
const newReport = (reporter, targetType, targetId, extra = {}) => ({
  reporterId: reporter,
  reporterName: reporter,
  targetType,
  targetId,
  targetTitle: 'Something',
  reason: 'scam',
  details: 'They asked for a deposit before viewing.',
  status: 'open',
  createdAt: serverTimestamp(),
  ...extra,
});
const reportDoc = (uid, id) => doc(as(uid).firestore(), `reports/${id}`);

test('users file one report per target as themselves; no self-reports or odd fields', async () => {
  await assertSucceeds(setDoc(reportDoc('tenant1', 'tenant1_property_p1'), newReport('tenant1', 'property', 'p1')));
  await assertFails(setDoc(reportDoc('tenant1', 'tenant1_property_p1'), newReport('tenant1', 'property', 'p1')), 'repeat');
  await assertFails(setDoc(reportDoc('tenant1', 'land1_property_p1'), newReport('land1', 'property', 'p1')), 'as someone else');
  await assertFails(setDoc(reportDoc('tenant1', 'tenant1_user_tenant1'), newReport('tenant1', 'user', 'tenant1')), 'self');
  await assertFails(setDoc(reportDoc('tenant1', 'tenant1_user_land1'), newReport('tenant1', 'user', 'land1', { reason: 'nope' })));
  await assertFails(setDoc(reportDoc('tenant1', 'tenant1_user_land1'), newReport('tenant1', 'user', 'land1', { status: 'resolved' })));
  await assertFails(setDoc(reportDoc('tenant1', 'tenant1_user_land1'), newReport('tenant1', 'user', 'land1', { details: 'x'.repeat(501) })));
  await assertFails(setDoc(reportDoc('tenant1', 'tenant1_user_land1'), newReport('tenant1', 'user', 'land1', { adminNote: 'x' })));
  await assertSucceeds(setDoc(reportDoc('tenant1', 'tenant1_user_land1'), newReport('tenant1', 'user', 'land1')));
});

test('only parties of a lease can open a dispute about it', async () => {
  await seedReviewLease();
  await assertSucceeds(setDoc(reportDoc('tenant1', 'tenant1_dispute_tenant1_p1'),
    newReport('tenant1', 'dispute', 'tenant1_p1', { reason: 'payment_dispute', leaseId: 'tenant1_p1' })));
  await assertFails(setDoc(reportDoc('land2', 'land2_dispute_tenant1_p1'),
    newReport('land2', 'dispute', 'tenant1_p1', { reason: 'payment_dispute' })));
});

test('reports: reporter and admin read; only admin resolves, once, with their own id', async () => {
  await assertSucceeds(setDoc(reportDoc('tenant1', 'tenant1_property_p1'), newReport('tenant1', 'property', 'p1')));
  await assertSucceeds(getDoc(reportDoc('tenant1', 'tenant1_property_p1')));
  await assertSucceeds(getDoc(reportDoc('admin1', 'tenant1_property_p1')));
  await assertFails(getDoc(reportDoc('land1', 'tenant1_property_p1')));
  const resolve = (extra = {}) => ({
    status: 'resolved', resolution: 'Listing removed', resolvedBy: 'admin1',
    resolvedAt: serverTimestamp(), updatedAt: serverTimestamp(), ...extra,
  });
  await assertFails(updateDoc(reportDoc('tenant1', 'tenant1_property_p1'), resolve({ resolvedBy: 'tenant1' })));
  await assertFails(updateDoc(reportDoc('admin1', 'tenant1_property_p1'), resolve({ resolvedBy: 'someone' })));
  await assertFails(updateDoc(reportDoc('admin1', 'tenant1_property_p1'), resolve({ reason: 'other' })));
  await assertSucceeds(updateDoc(reportDoc('admin1', 'tenant1_property_p1'), resolve()));
  await assertFails(updateDoc(reportDoc('admin1', 'tenant1_property_p1'), resolve()), 'already settled');
});

test('open reports list is admin-only', async () => {
  const q = (uid) => getDocs(query(collection(as(uid).firestore(), 'reports'), where('status', '==', 'open')));
  await assertSucceeds(q('admin1'));
  await assertFails(q('tenant1'));
  await assertSucceeds(getDocs(query(collection(as('tenant1').firestore(), 'reports'), where('reporterId', '==', 'tenant1'))));
});

test('fraud flags: admin reads and decides; nobody creates them from the client', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'fraud_flags/property_p1'), {
      targetType: 'property', targetId: 'p1', title: 'Cheap', score: 75, level: 'high',
      signals: [], status: 'open',
    });
  });
  const f = (uid) => doc(as(uid).firestore(), 'fraud_flags/property_p1');
  await assertSucceeds(getDoc(f('admin1')));
  await assertFails(getDoc(f('land1')));
  await assertFails(setDoc(doc(as('admin1').firestore(), 'fraud_flags/property_p2'), { status: 'open' }));
  const decide = (extra = {}) => ({
    status: 'confirmed', resolvedBy: 'admin1', resolvedAt: serverTimestamp(), updatedAt: serverTimestamp(), ...extra,
  });
  await assertFails(updateDoc(f('land1'), decide({ resolvedBy: 'land1' })));
  await assertFails(updateDoc(f('admin1'), decide({ score: 0 })), 'cannot edit the score');
  await assertFails(updateDoc(f('admin1'), decide({ status: 'open' })));
  await assertSucceeds(updateDoc(f('admin1'), decide()));
});

test('admin can read every payment; others only their own', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'payments/x1'), {
      tenantId: 'tenant1', landlordId: 'land1', status: 'paid', amountCentavos: 1000, createdAt: new Date(),
    });
  });
  await assertSucceeds(getDoc(doc(as('admin1').firestore(), 'payments/x1')));
  await assertSucceeds(getDocs(collection(as('admin1').firestore(), 'payments')));
  await assertFails(getDocs(collection(as('land2').firestore(), 'payments')));
});
