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
