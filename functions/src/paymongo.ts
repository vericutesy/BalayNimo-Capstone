// Minimal PayMongo client (Checkout Sessions). Test mode is selected purely by
// the key you provide (sk_test_...). The secret never leaves Cloud Functions.

const API = "https://api.paymongo.com/v1";

export interface CheckoutRequest {
  amountCentavos: number;
  name: string;
  description: string;
  paymentId: string;
  successUrl: string;
  cancelUrl: string;
}

export interface CheckoutSession {
  id: string;
  checkoutUrl: string;
}

function auth(secretKey: string): string {
  return "Basic " + Buffer.from(`${secretKey}:`).toString("base64");
}

export function buildCheckoutBody(r: CheckoutRequest) {
  return {
    data: {
      attributes: {
        send_email_receipt: false,
        show_description: true,
        show_line_items: true,
        description: r.description,
        line_items: [
          { currency: "PHP", amount: r.amountCentavos, name: r.name, quantity: 1 },
        ],
        payment_method_types: ["gcash", "paymaya"],
        success_url: r.successUrl,
        cancel_url: r.cancelUrl,
        metadata: { paymentId: r.paymentId },
      },
    },
  };
}

export async function createCheckoutSession(
  secretKey: string,
  r: CheckoutRequest,
  fetchFn: typeof fetch = fetch,
): Promise<CheckoutSession> {
  const res = await fetchFn(`${API}/checkout_sessions`, {
    method: "POST",
    headers: {
      accept: "application/json",
      "content-type": "application/json",
      authorization: auth(secretKey),
    },
    body: JSON.stringify(buildCheckoutBody(r)),
  });
  if (!res.ok) {
    throw new Error(`PayMongo ${res.status}`);
  }
  const json = (await res.json()) as {
    data: { id: string; attributes: { checkout_url: string } };
  };
  return { id: json.data.id, checkoutUrl: json.data.attributes.checkout_url };
}

export interface PaidEvent {
  paymentId: string;
  checkoutSessionId: string;
  paymongoPaymentId: string | null;
  method: "gcash" | "maya" | "other";
}

/** Extracts what we need from a `checkout_session.payment.paid` webhook body. */
export function parsePaidEvent(body: unknown): PaidEvent | null {
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  const b = body as any;
  const attrs = b?.data?.attributes;
  if (attrs?.type !== "checkout_session.payment.paid") return null;
  const session = attrs?.data;
  const paymentId = session?.attributes?.metadata?.paymentId;
  if (typeof paymentId !== "string" || !paymentId) return null;
  const pay = session?.attributes?.payments?.[0];
  const src: string | undefined = pay?.attributes?.source?.type;
  return {
    paymentId,
    checkoutSessionId: String(session?.id ?? ""),
    paymongoPaymentId: pay?.id ?? null,
    method: src === "gcash" ? "gcash" : src === "paymaya" ? "maya" : "other",
  };
}
