// Rule-based fraud signals for listings and reported users. Pure and explainable:
// every flag lists the signals that raised it so an admin can see why.
// These are hints for a human reviewer, never automatic bans.

export interface Signal {
  code: string;
  points: number;
  detail: string;
}

export interface Assessment {
  score: number; // 0..100
  level: "low" | "medium" | "high";
  signals: Signal[];
}

/** A flag is created when the score reaches this. */
export const FLAG_THRESHOLD = 40;
export const HIGH_THRESHOLD = 70;

export function levelFor(score: number): Assessment["level"] {
  return score >= HIGH_THRESHOLD ? "high" : score >= FLAG_THRESHOLD ? "medium" : "low";
}

function finish(signals: Signal[]): Assessment {
  const score = Math.min(100, signals.reduce((a, s) => a + s.points, 0));
  return { score, level: levelFor(score), signals };
}

export function median(values: number[]): number | null {
  if (values.length === 0) return null;
  const v = [...values].sort((a, b) => a - b);
  const mid = Math.floor(v.length / 2);
  return v.length % 2 === 1 ? v[mid] : (v[mid - 1] + v[mid]) / 2;
}

const PHONE = /(\+?63|0)[\s-]?9\d{2}[\s-]?\d{3}[\s-]?\d{4}/;
const EMAIL = /[^\s@]+@[^\s@]+\.[a-z]{2,}/i;
const SOCIAL = /\b(viber|whatsapp|telegram|messenger|fb\.com|facebook\.com|wechat)\b/i;
const OFF_APP_PAYMENT =
  /\b(western union|remittance|palawan|send (me )?money|reservation fee|reserve now|pay before (the )?(viewing|visit)|down ?payment first|gcash me|bank transfer first)\b/i;

export interface ListingInput {
  priceCentavos: number;
  description: string;
  /** Prices of other active listings of the same type in the same city. */
  comparablePrices: number[];
  /** How many listings this landlord created in the last 24 hours (including this one). */
  landlordListingsLast24h: number;
  imageCount: number;
}

export const MIN_COMPARABLES = 3;

export function assessListing(i: ListingInput): Assessment {
  const signals: Signal[] = [];

  const med = i.comparablePrices.length >= MIN_COMPARABLES ? median(i.comparablePrices) : null;
  if (med !== null && med > 0 && i.priceCentavos > 0) {
    const ratio = i.priceCentavos / med;
    if (ratio < 0.4) {
      signals.push({ code: "price_far_below_market", points: 40,
        detail: `Rent is ${Math.round(ratio * 100)}% of the local median.` });
    } else if (ratio < 0.6) {
      signals.push({ code: "price_below_market", points: 20,
        detail: `Rent is ${Math.round(ratio * 100)}% of the local median.` });
    }
  }

  if (OFF_APP_PAYMENT.test(i.description)) {
    signals.push({ code: "payment_outside_app", points: 35, detail: "Description asks for money before a viewing or outside the app." });
  }
  if (PHONE.test(i.description) || EMAIL.test(i.description) || SOCIAL.test(i.description)) {
    signals.push({ code: "contact_in_description", points: 20, detail: "Description contains contact details to move the chat off the app." });
  }
  if (i.landlordListingsLast24h >= 3) {
    signals.push({ code: "listing_burst", points: 25,
      detail: `${i.landlordListingsLast24h} listings created in 24 hours.` });
  }
  if (i.imageCount < 3) {
    signals.push({ code: "few_photos", points: 10, detail: "Fewer than 3 photos." });
  }
  return finish(signals);
}

export const REPORT_WINDOW_DAYS = 30;
export const REPORTERS_FOR_FLAG = 3;

/** Distinct people reporting the same target recently. */
export function assessReports(reporterIds: string[]): Assessment {
  const distinct = new Set(reporterIds).size;
  const signals: Signal[] = [];
  if (distinct >= REPORTERS_FOR_FLAG) {
    signals.push({ code: "multiple_reports", points: Math.min(100, 30 + distinct * 15),
      detail: `${distinct} different people reported this in ${REPORT_WINDOW_DAYS} days.` });
  }
  return finish(signals);
}

export interface ExistingFlag {
  status: string;
  score: number;
}

/**
 * Whether to (re)write a flag. A cleared or confirmed flag only comes back if the
 * evidence got stronger, so admins are not nagged about the same thing twice.
 */
export function shouldWriteFlag(next: Assessment, existing: ExistingFlag | null): boolean {
  if (next.score < FLAG_THRESHOLD) return false;
  if (!existing) return true;
  if (existing.status === "open") return next.score !== existing.score;
  return next.score > existing.score;
}
