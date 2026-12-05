import { createHmac, timingSafeEqual } from "node:crypto";

/**
 * Verifies a PayMongo webhook. Header format: `t=<ts>,te=<test sig>,li=<live sig>`
 * where the signature is HMAC-SHA256 of `<ts>.<raw body>` with the webhook secret.
 * In test mode the `te` value is the one that must match.
 */
export function verifyPaymongoSignature(
  header: string | undefined,
  rawBody: string,
  secret: string,
  opts: { live?: boolean; nowMs?: number; toleranceSec?: number } = {},
): boolean {
  if (!header || !secret) return false;
  const parts: Record<string, string> = {};
  for (const kv of header.split(",")) {
    const i = kv.indexOf("=");
    if (i > 0) parts[kv.slice(0, i).trim()] = kv.slice(i + 1).trim();
  }
  const t = parts["t"];
  const sig = opts.live ? parts["li"] : parts["te"];
  if (!t || !sig) return false;

  const tolerance = opts.toleranceSec ?? 600;
  const now = opts.nowMs ?? Date.now();
  const ts = Number(t);
  if (!Number.isFinite(ts) || Math.abs(now / 1000 - ts) > tolerance) return false;

  const expected = createHmac("sha256", secret).update(`${t}.${rawBody}`).digest("hex");
  const a = Buffer.from(expected, "utf8");
  const b = Buffer.from(sig, "utf8");
  return a.length === b.length && timingSafeEqual(a, b);
}
