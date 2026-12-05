// Pure payment logic. Mirrors lib/features/payments/domain/payment.dart
// (grace days, late fee, period keys). Keep the two in sync.
//
// Dates here are CALENDAR dates in Philippine time, represented as UTC-midnight
// Date objects (use the getUTC* getters). Convert real instants with toCalendar().

export const GRACE_DAYS = 3;
export const LATE_FEE_RATE = 0.03; // flat, charged once per overdue month
const MANILA_OFFSET_MS = 8 * 3_600_000;
const MS_DAY = 86_400_000;

export type PaymentType = "rent" | "deposit" | "advance";

export interface LeaseLite {
  rentCentavos: number;
  depositCentavos: number;
  advanceCentavos: number;
  paymentDueDay: number;
  startDate: Date; // calendar date
  endDate: Date; // calendar date
  status: string;
}

/** Calendar date (Manila) of an instant, as a UTC-midnight Date. */
export function toCalendar(instant: Date): Date {
  const m = new Date(instant.getTime() + MANILA_OFFSET_MS);
  return new Date(Date.UTC(m.getUTCFullYear(), m.getUTCMonth(), m.getUTCDate()));
}

export function cal(year: number, month: number, day: number): Date {
  return new Date(Date.UTC(year, month - 1, day));
}

export function daysBetween(a: Date, b: Date): number {
  return Math.round((b.getTime() - a.getTime()) / MS_DAY);
}

/** `YYYY-MM` key of the month a rent payment belongs to. */
export function periodKey(d: Date): string {
  const m = String(d.getUTCMonth() + 1).padStart(2, "0");
  return `${d.getUTCFullYear()}-${m}`;
}

/** Parses a `YYYY-MM` key; null when malformed. */
export function parsePeriodKey(key: string): { year: number; month: number } | null {
  const m = /^(\d{4})-(0[1-9]|1[0-2])$/.exec(key);
  return m ? { year: Number(m[1]), month: Number(m[2]) } : null;
}

/** Due date of the given month, or null when outside the lease term. */
export function dueDateFor(lease: LeaseLite, key: string): Date | null {
  const p = parsePeriodKey(key);
  if (!p) return null;
  const d = cal(p.year, p.month, lease.paymentDueDay);
  return d >= lease.startDate && d <= lease.endDate ? d : null;
}

export function lateFee(rentCentavos: number, dueDate: Date, today: Date): number {
  return daysBetween(dueDate, today) > GRACE_DAYS ? Math.round(rentCentavos * LATE_FEE_RATE) : 0;
}

export interface AmountDue {
  amountCentavos: number;
  lateFeeCentavos: number;
}

/** What the tenant must pay today, or an error message. */
export function amountDue(
  lease: LeaseLite,
  type: PaymentType,
  key: string | null,
  today: Date,
): AmountDue | { error: string } {
  if (lease.status !== "active") return { error: "Lease is not active." };
  if (type === "deposit") return { amountCentavos: lease.depositCentavos, lateFeeCentavos: 0 };
  if (type === "advance") return { amountCentavos: lease.advanceCentavos, lateFeeCentavos: 0 };
  if (!key) return { error: "A rent period is required." };
  const due = dueDateFor(lease, key);
  if (!due) return { error: "That month is outside the lease term." };
  const fee = lateFee(lease.rentCentavos, due, today);
  return { amountCentavos: lease.rentCentavos + fee, lateFeeCentavos: fee };
}

/** Deterministic id: one payment document per obligation. */
export function paymentId(leaseId: string, type: PaymentType, key: string | null): string {
  return type === "rent" ? `${leaseId}_rent_${key}` : `${leaseId}_${type}`;
}

/** Receipt number like BN-202703-1A2B3C (month paid + hash of the payment id). */
export function receiptNumber(paidOn: Date, id: string): string {
  let h = 0;
  for (const c of id) h = (h * 31 + c.charCodeAt(0)) >>> 0;
  const tag = h.toString(16).toUpperCase().padStart(6, "0").slice(-6);
  return `BN-${periodKey(paidOn).replace("-", "")}-${tag}`;
}

export type ReminderKind = "due_soon" | "due_today" | "overdue_1" | "overdue_7";

/** When to nudge a tenant about an unpaid rent month; null = stay quiet today. */
export function reminderKind(dueDate: Date, today: Date): ReminderKind | null {
  const d = daysBetween(today, dueDate); // positive = still ahead
  if (d === 3) return "due_soon";
  if (d === 0) return "due_today";
  if (d === -1) return "overdue_1";
  if (d === -7) return "overdue_7";
  return null;
}
