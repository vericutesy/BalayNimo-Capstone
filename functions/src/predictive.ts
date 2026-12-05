// Explainable predictive-maintenance scoring. Deterministic and rule-based on
// purpose: every point of risk maps to a sentence the landlord can read.
// For each (property, category) it looks at the repair history and estimates
// how likely the problem is to come back soon.

export type Priority = "low" | "medium" | "high" | "urgent";
export type RiskLevel = "low" | "medium" | "high";

export interface RequestLite {
  createdAt: Date;
  resolvedAt: Date | null;
  priority: Priority;
  costCentavos: number | null;
  status: string;
}

export interface Assessment {
  risk: number; // 0..100
  level: RiskLevel;
  reasons: string[];
  predictedNext: Date | null;
  requestsLast12Months: number;
}

export const ALERT_THRESHOLD = 40; // alerts are created for medium risk and above
export const REACTIVATE_DELTA = 15; // dismissed alerts return when risk rises by this much
const DAY = 86_400_000;
const WINDOW_DAYS = 730;
const FREQUENCY_POINTS = [0, 20, 45, 70, 90];
const REPEAT_WINDOW_DAYS = 60;

export function daysBetween(a: Date, b: Date): number {
  return Math.round((b.getTime() - a.getTime()) / DAY);
}

export function levelFor(risk: number): RiskLevel {
  return risk >= 70 ? "high" : risk >= ALERT_THRESHOLD ? "medium" : "low";
}

export function assess(history: RequestLite[], today: Date): Assessment {
  const recent = history
    .filter((r) => r.status !== "cancelled" && daysBetween(r.createdAt, today) <= WINDOW_DAYS)
    .sort((a, b) => a.createdAt.getTime() - b.createdAt.getTime());
  if (recent.length === 0) {
    return { risk: 0, level: "low", reasons: [], predictedNext: null, requestsLast12Months: 0 };
  }

  const reasons: string[] = [];
  let risk = 0;

  // 1. Frequency in the last 12 months.
  const last12 = recent.filter((r) => daysBetween(r.createdAt, today) <= 365);
  const n = last12.length;
  const freq = FREQUENCY_POINTS[Math.min(n, 4)];
  if (freq > 0) {
    risk += freq;
    reasons.push(`${n} report${n === 1 ? "" : "s"} in the last 12 months.`);
  }

  // 2. Repeat failures: a new report soon after the previous one was marked fixed.
  let repeats = 0;
  for (let i = 1; i < recent.length; i++) {
    const prev = recent[i - 1];
    if (prev.resolvedAt && daysBetween(prev.resolvedAt, recent[i].createdAt) <= REPEAT_WINDOW_DAYS) repeats++;
  }
  if (repeats > 0) {
    risk += Math.min(30, repeats * 15);
    reasons.push(`${repeats} repeat report${repeats === 1 ? "" : "s"} within ${REPEAT_WINDOW_DAYS} days of a fix.`);
  }

  // 3. Severity of recent reports.
  if (n >= 2) {
    const severe = last12.filter((r) => r.priority === "high" || r.priority === "urgent").length;
    const pts = Math.round((severe / n) * 15);
    if (pts > 0) {
      risk += pts;
      reasons.push(`${severe} of ${n} recent reports were high or urgent.`);
    }
  }

  // 4. Typical interval between reports -> when the next one is likely.
  let predictedNext: Date | null = null;
  if (recent.length >= 2) {
    const gaps: number[] = [];
    for (let i = 1; i < recent.length; i++) gaps.push(daysBetween(recent[i - 1].createdAt, recent[i].createdAt));
    const avg = gaps.reduce((a, b) => a + b, 0) / gaps.length;
    const last = recent[recent.length - 1].createdAt;
    predictedNext = new Date(last.getTime() + Math.round(avg) * DAY);
    const until = daysBetween(today, predictedNext);
    const sinceLast = daysBetween(last, today);
    const lapsed = until <= 0 && sinceLast > 2 * Math.max(avg, 1);
    if (!lapsed) {
      const pts = until <= 0 ? 20 : until <= 30 ? 15 : until <= 60 ? 8 : 0;
      if (pts > 0) {
        risk += pts;
        reasons.push(
          until <= 0
            ? `Reports usually come about every ${Math.round(avg)} days; the next one is due now.`
            : `Reports usually come about every ${Math.round(avg)} days; the next is expected in ~${until} days.`,
        );
      }
    }
  }

  // 5. Rising repair cost.
  const costs = recent.map((r) => r.costCentavos).filter((c): c is number => typeof c === "number" && c > 0);
  if (costs.length >= 2) {
    const latest = costs[costs.length - 1];
    const prior = costs.slice(0, -1);
    const mean = prior.reduce((a, b) => a + b, 0) / prior.length;
    if (latest > mean * 1.5) {
      risk += 10;
      reasons.push("The latest repair cost 50% more than earlier ones.");
    }
  }

  // 6. Still unresolved.
  const open = recent.filter((r) => !r.resolvedAt && r.status !== "closed").length;
  if (open > 0) {
    risk += 10;
    reasons.push(`${open} report${open === 1 ? " is" : "s are"} still unresolved.`);
  }

  risk = Math.min(100, risk);
  return { risk, level: levelFor(risk), reasons, predictedNext, requestsLast12Months: n };
}

const ACTIONS: Record<string, string> = {
  plumbing: "Schedule a plumbing inspection (pipes, faucets, water heater) before the next leak.",
  electrical: "Have an electrician check wiring, breakers and outlets.",
  appliance: "Service or replace the failing appliance before it breaks down again.",
  structural: "Inspect walls, ceiling and roof for water damage or cracks.",
  pest: "Book a pest-control treatment and seal entry points.",
  other: "Do a general walk-through inspection of the unit.",
};

export function suggestedAction(category: string): string {
  return ACTIONS[category] ?? ACTIONS.other;
}

export interface ExistingAlert {
  status: "active" | "dismissed" | "actioned";
  riskScore: number;
}

export type AlertDecision = "create" | "update" | "keep" | "delete";

/**
 * What to do with the stored alert given a fresh risk score.
 * - low risk: remove any alert
 * - dismissed/actioned: stay quiet unless risk rose by REACTIVATE_DELTA
 */
export function decideAlert(existing: ExistingAlert | null, risk: number): AlertDecision {
  if (risk < ALERT_THRESHOLD) return existing ? "delete" : "keep";
  if (!existing) return "create";
  if (existing.status === "active") return "update";
  return risk >= existing.riskScore + REACTIVATE_DELTA ? "update" : "keep";
}
