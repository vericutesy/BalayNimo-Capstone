// Explainable trust scores (0-100) for landlords and tenants.
// Pure functions: every component is visible in the returned breakdown so the
// score can be shown to the user and defended in the thesis.

export const PRIOR_MEAN = 3.5; // new users start near the middle, not at zero
export const PRIOR_WEIGHT = 3; // "3 imaginary reviews" of the prior mean
const NEUTRAL = 70; // used when a signal has no data yet

/** Bayesian average: few reviews barely move a score away from the prior. */
export function bayesianRating(ratings: number[]): number {
  const n = ratings.length;
  const sum = ratings.reduce((a, b) => a + b, 0);
  return (PRIOR_MEAN * PRIOR_WEIGHT + sum) / (PRIOR_WEIGHT + n);
}

/** 1..5 stars -> 0..100. */
export function ratingToPoints(avg: number): number {
  return Math.max(0, Math.min(100, ((avg - 1) / 4) * 100));
}

export function plainAverage(ratings: number[]): number | null {
  return ratings.length === 0 ? null : ratings.reduce((a, b) => a + b, 0) / ratings.length;
}

export interface TrustResult {
  score: number;
  breakdown: Record<string, number>;
}

const round = (n: number) => Math.round(n);

export interface LandlordInputs {
  ratings: number[];
  verified: boolean;
  /** Share (0..1) of resolved maintenance requests fixed within the target time; null = no data. */
  slaShare: number | null;
  /** Leases that were ever active (experience). */
  leaseCount: number;
}

export function landlordTrust(i: LandlordInputs): TrustResult {
  const rating = ratingToPoints(bayesianRating(i.ratings));
  const maintenance = i.slaShare === null ? NEUTRAL : i.slaShare * 100;
  const verification = i.verified ? 100 : 40;
  const experience = Math.min(100, 50 + 10 * i.leaseCount);
  const score = round(rating * 0.5 + maintenance * 0.2 + verification * 0.15 + experience * 0.15);
  return {
    score,
    breakdown: {
      rating: round(rating),
      maintenance: round(maintenance),
      verification,
      experience,
    },
  };
}

export interface TenantInputs {
  ratings: number[];
  verified: boolean;
  /** Share (0..1) of paid rent months that had no late fee; null = no payments yet. */
  onTimeShare: number | null;
}

export function tenantTrust(i: TenantInputs): TrustResult {
  const rating = ratingToPoints(bayesianRating(i.ratings));
  const payments = i.onTimeShare === null ? NEUTRAL : i.onTimeShare * 100;
  const verification = i.verified ? 100 : 40;
  const score = round(rating * 0.4 + payments * 0.4 + verification * 0.2);
  return { score, breakdown: { rating: round(rating), payments: round(payments), verification } };
}

/** Maintenance target hours, same as the app's MaintenancePriority. */
export const SLA_HOURS: Record<string, number> = { low: 336, medium: 168, high: 72, urgent: 24 };

export function withinSla(priority: string, createdMs: number, resolvedMs: number): boolean {
  const hours = (resolvedMs - createdMs) / 3_600_000;
  return hours <= (SLA_HOURS[priority] ?? SLA_HOURS.medium);
}
