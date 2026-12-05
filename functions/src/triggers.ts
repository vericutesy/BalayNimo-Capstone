import { FieldValue, Timestamp, getFirestore } from "firebase-admin/firestore";
import { getMessaging } from "firebase-admin/messaging";
import { onDocumentCreated, onDocumentWritten } from "firebase-functions/v2/firestore";

import {
  Note,
  applicationNotes,
  leaseNotes,
  maintenanceCommentNote,
  maintenanceNotes,
  noteId,
  propertyNotes,
} from "./notifications";

const REGION = "asia-southeast1";
type Doc = FirebaseFirestore.DocumentData | undefined;

function stampOf(after: Doc): number {
  const t = after?.updatedAt as Timestamp | undefined;
  return t?.toMillis() ?? Date.now();
}

async function writeNotes(collection: string, docId: string, notes: Note[], stamp: number): Promise<void> {
  const db = getFirestore();
  for (const n of notes) {
    if (!n.userId) continue;
    try {
      // create() de-duplicates trigger retries (same change => same id).
      await db.doc(`notifications/${noteId(collection, docId, n, stamp, n.userId)}`).create({
        userId: n.userId,
        type: n.type,
        title: n.title,
        body: n.body,
        data: { route: n.route },
        read: false,
        createdAt: FieldValue.serverTimestamp(),
      });
    } catch {
      /* already created */
    }
  }
}

export const onApplicationWritten = onDocumentWritten(
  { document: "applications/{id}", region: REGION },
  async (e) => {
    const after = e.data?.after.data();
    await writeNotes("app", e.params.id, applicationNotes(e.params.id, e.data?.before.data(), after), stampOf(after));
  },
);

export const onLeaseWritten = onDocumentWritten(
  { document: "leases/{id}", region: REGION },
  async (e) => {
    const after = e.data?.after.data();
    await writeNotes("lease", e.params.id, leaseNotes(e.params.id, e.data?.before.data(), after), stampOf(after));
  },
);

export const onMaintenanceStatus = onDocumentWritten(
  { document: "maintenance_requests/{id}", region: REGION },
  async (e) => {
    const after = e.data?.after.data();
    await writeNotes("mnt", e.params.id, maintenanceNotes(e.params.id, e.data?.before.data(), after), stampOf(after));
  },
);

export const onMaintenanceComment = onDocumentCreated(
  { document: "maintenance_requests/{id}/updates/{uid}", region: REGION },
  async (e) => {
    const d = e.data?.data();
    if (!d) return;
    const req = await getFirestore().doc(`maintenance_requests/${e.params.id}`).get();
    const note = maintenanceCommentNote(e.params.id, req.data(), d.authorId, d.authorName ?? "", d.text ?? "");
    if (note) await writeNotes("mntc", e.params.id, [note], stampOf(d) + Math.floor(Math.random() * 1000));
  },
);

export const onPropertyReviewed = onDocumentWritten(
  { document: "properties/{id}", region: REGION },
  async (e) => {
    const after = e.data?.after.data();
    await writeNotes("prop", e.params.id, propertyNotes(e.params.id, e.data?.before.data(), after), stampOf(after));
  },
);

/** New chat message -> one rolling "message" notification per conversation and recipient. */
export const onMessageCreated = onDocumentCreated(
  { document: "conversations/{cid}/messages/{mid}", region: REGION },
  async (e) => {
    const m = e.data?.data();
    if (!m) return;
    const db = getFirestore();
    const conv = (await db.doc(`conversations/${e.params.cid}`).get()).data();
    if (!conv) return;
    const participants: string[] = conv.participants ?? [];
    const recipient = participants.find((p) => p !== m.senderId);
    if (!recipient) return;
    const senderName: string = conv.names?.[m.senderId] ?? "New message";
    await db.doc(`notifications/msg_${e.params.cid}_${recipient}`).set({
      userId: recipient,
      type: "message",
      title: senderName,
      body: String(m.text ?? "").slice(0, 100),
      data: { route: `/chat/${e.params.cid}` },
      read: false,
      createdAt: FieldValue.serverTimestamp(),
    });
  },
);

/** Pushes every unread notification (new, or rolled-over message) to the user's devices. */
export const onNotificationWritten = onDocumentWritten(
  { document: "notifications/{id}", region: REGION },
  async (e) => {
    const after = e.data?.after.data();
    const before = e.data?.before.data();
    if (!after || after.read !== false) return;
    if (before && before.read === false && before.body === after.body) return;

    const db = getFirestore();
    const tokensSnap = await db.collection(`users/${after.userId}/fcm_tokens`).limit(10).get();
    const tokens = tokensSnap.docs.map((d) => d.id);
    if (tokens.length === 0) return;

    const res = await getMessaging().sendEachForMulticast({
      tokens,
      notification: { title: String(after.title ?? ""), body: String(after.body ?? "") },
      data: { route: String(after.data?.route ?? "") },
      android: { priority: "high", notification: { channelId: "balaynimo_default" } },
    });

    // Drop tokens that are no longer valid.
    await Promise.all(
      res.responses.map((r, i) => {
        const code = r.error?.code;
        return code === "messaging/registration-token-not-registered" || code === "messaging/invalid-registration-token"
          ? tokensSnap.docs[i].ref.delete()
          : null;
      }),
    );
  },
);
