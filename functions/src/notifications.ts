// Pure builders that turn a Firestore document change into notifications.
// No Firebase imports, so they are unit-testable. Each returns zero or more notes;
// `key` makes the notification id unique per kind of change.

export interface Note {
  userId: string;
  type: string;
  title: string;
  body: string;
  route: string;
  key: string;
}

type Data = Record<string, unknown> | undefined;

const s = (v: unknown): string => (typeof v === "string" ? v : "");

/** applications/{id}: new application, decisions, visit proposals and replies. */
export function applicationNotes(id: string, before: Data, after: Data): Note[] {
  if (!after) return [];
  const out: Note[] = [];
  const route = `/applications/${id}`;
  const title = s(after.propertyTitle);
  const landlordId = s(after.landlordId);
  const tenantId = s(after.tenantId);

  if (!before) {
    out.push({ userId: landlordId, type: "application", key: "new", route,
      title: "New application", body: `${s(after.tenantName)} applied for ${title}.` });
    return out;
  }

  if (before.status !== after.status) {
    switch (after.status) {
      case "under_review":
        out.push({ userId: tenantId, type: "application", key: "review", route,
          title: "Application under review", body: `The landlord is reviewing your application for ${title}.` });
        break;
      case "approved":
        out.push({ userId: tenantId, type: "application", key: "approved", route,
          title: "Application approved", body: `Good news! Your application for ${title} was approved.` });
        break;
      case "rejected":
        out.push({ userId: tenantId, type: "application", key: "rejected", route,
          title: "Application not accepted", body: `Your application for ${title} was not accepted.` });
        break;
      case "withdrawn":
        out.push({ userId: landlordId, type: "application", key: "withdrawn", route,
          title: "Application withdrawn", body: `${s(after.tenantName)} withdrew their application for ${title}.` });
        break;
      case "submitted": // re-applied after withdrawing
        out.push({ userId: landlordId, type: "application", key: "reapplied", route,
          title: "New application", body: `${s(after.tenantName)} applied again for ${title}.` });
        break;
    }
  }

    if (before.visitStatus !== after.visitStatus ||
      JSON.stringify(before.visitAt) !== JSON.stringify(after.visitAt)) {
    const other = (uid: string) => (uid === tenantId ? landlordId : tenantId);
    const by = s(after.visitBy) || landlordId;
    switch (after.visitStatus) {
      case "proposed":
        out.push({ userId: other(by), type: "visit", key: "visit_proposed", route,
          title: "Visit time proposed", body: `A visit time was proposed for ${title}. Please confirm.` });
        break;
      case "confirmed":
        out.push({ userId: by, type: "visit", key: "visit_confirmed", route,
          title: "Visit confirmed", body: `Your visit time for ${title} was confirmed.` });
        break;
      case "declined":
        out.push({ userId: by, type: "visit", key: "visit_declined", route,
          title: "Visit declined", body: `Your visit time for ${title} was declined.` });
        break;
      case "cancelled":
        out.push({ userId: other(by), type: "visit", key: "visit_cancelled", route,
          title: "Visit cancelled", body: `The visit to ${title} was cancelled.` });
        break;
    }
  }
  return out;
}

/** leases/{id}: ready to sign, signatures, activation, renewal/termination requests. */
export function leaseNotes(id: string, before: Data, after: Data): Note[] {
  if (!after) return [];
  const out: Note[] = [];
  const route = `/leases/${id}`;
  const title = s(after.propertyTitle);
  const landlordId = s(after.landlordId);
  const tenantId = s(after.tenantId);

  if (!before) {
    out.push({ userId: tenantId, type: "lease", key: "created", route,
      title: "Lease ready to sign", body: `Your lease for ${title} is ready. Review and sign it.` });
    return out;
  }

  if (!before.landlordSignedAt && after.landlordSignedAt && after.status !== "active") {
    out.push({ userId: tenantId, type: "lease", key: "landlord_signed", route,
      title: "Landlord signed the lease", body: `Please sign your lease for ${title}.` });
  }
  if (!before.tenantSignedAt && after.tenantSignedAt && after.status !== "active") {
    out.push({ userId: landlordId, type: "lease", key: "tenant_signed", route,
      title: "Tenant signed the lease", body: `${s(after.tenantName)} signed. Sign to activate ${title}.` });
  }
  if (before.status !== "active" && after.status === "active" && before.status === "pending_signature") {
    for (const userId of [landlordId, tenantId]) {
      out.push({ userId, type: "lease", key: "active", route,
        title: "Lease is active", body: `The lease for ${title} is now active.` });
    }
  }

  if (before.status !== after.status) {
    const req = (after.request ?? before.request) as Record<string, unknown> | undefined;
    const by = s(req?.by);
    const other = by === landlordId ? tenantId : landlordId;
    if (after.status === "renewal_requested") {
      out.push({ userId: other, type: "lease", key: "renewal_req", route,
        title: "Renewal requested", body: `A lease renewal was requested for ${title}.` });
    } else if (after.status === "termination_requested") {
      out.push({ userId: other, type: "lease", key: "termination_req", route,
        title: "Early termination requested", body: `Early termination was requested for ${title}.` });
    } else if (
      (before.status === "renewal_requested" || before.status === "termination_requested") &&
      (after.status === "active" || after.status === "terminated")
    ) {
      out.push({ userId: by, type: "lease", key: "request_answered", route,
        title: "Request answered", body: `Your request for ${title} was ${after.status === "terminated" ? "accepted" : "answered"}.` });
    }
  }
  return out;
}

const STATUS_TEXT: Record<string, string> = {
  acknowledged: "was acknowledged",
  scheduled: "has a scheduled visit",
  in_progress: "is being worked on",
  resolved: "was marked resolved",
};

/** maintenance_requests/{id}: new request and status changes. */
export function maintenanceNotes(id: string, before: Data, after: Data): Note[] {
  if (!after) return [];
  const route = `/maintenance/${id}`;
  const title = s(after.title);
  const landlordId = s(after.landlordId);
  const tenantId = s(after.tenantId);

  if (!before) {
    return [{ userId: landlordId, type: "maintenance", key: "new", route,
      title: s(after.priority) === "urgent" ? "Urgent maintenance request" : "New maintenance request",
      body: `${s(after.tenantName)}: ${title}` }];
  }
  if (before.status === after.status) return [];

  const st = s(after.status);
  if (STATUS_TEXT[st]) {
    return [{ userId: tenantId, type: "maintenance", key: `status_${st}`, route,
      title: "Maintenance update", body: `Your request "${title}" ${STATUS_TEXT[st]}.` }];
  }
  if (st === "closed") {
    return [{ userId: landlordId, type: "maintenance", key: "closed", route,
      title: "Repair confirmed", body: `${s(after.tenantName)} confirmed "${title}" is fixed.` }];
  }
  if (st === "cancelled") {
    return [{ userId: landlordId, type: "maintenance", key: "cancelled", route,
      title: "Request cancelled", body: `${s(after.tenantName)} cancelled "${title}".` }];
  }
  if (st === "open" && before.status === "resolved") {
    return [{ userId: landlordId, type: "maintenance", key: "reopened", route,
      title: "Request reopened", body: `${s(after.tenantName)} says "${title}" is not fixed.` }];
  }
  return [];
}

/** A comment on a maintenance request goes to the other party. */
export function maintenanceCommentNote(
  requestId: string,
  request: Data,
  authorId: string,
  authorName: string,
  text: string,
): Note | null {
  if (!request) return null;
  const tenantId = s(request.tenantId);
  const landlordId = s(request.landlordId);
  const userId = authorId === tenantId ? landlordId : authorId === landlordId ? tenantId : "";
  if (!userId) return null;
  return {
    userId, type: "maintenance", key: "comment", route: `/maintenance/${requestId}`,
    title: authorName || "New message", body: text.slice(0, 100),
  };
}

/** properties/{id}: tell the landlord when an admin approves or rejects a listing. */
export function propertyNotes(id: string, before: Data, after: Data): Note[] {
  if (!before || !after || before.status === after.status) return [];
  const userId = s(after.landlordId);
  const title = s(after.title) || "Your listing";
  const route = `/property/${id}`;
  if (before.status === "pending_review" && after.status === "active") {
    return [{ userId, type: "listing", key: "approved", route,
      title: "Listing approved", body: `${title} is now live.` }];
  }
  if (before.status === "pending_review" && after.status === "rejected") {
    return [{ userId, type: "listing", key: "rejected", route,
      title: "Listing needs changes", body: `${title} was not approved. Open it to see the reason.` }];
  }
  return [];
}

/** Notification document id: unique per change, stable across trigger retries. */
export function noteId(collection: string, docId: string, note: Note, stamp: number, uid: string): string {
  return `n_${collection}_${docId}_${note.key}_${stamp}_${uid.slice(0, 6)}`;
}
