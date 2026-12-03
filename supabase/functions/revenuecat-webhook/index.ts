// Supabase Edge Function: revenuecat-webhook
// Receives RevenueCat subscription events and updates public.profiles
// (the authoritative table read by ai.ts / kie-generate / subscription.ts).
//
// Replaces the broken hono.ts handler, which wrote to a non-existent `users`
// table and was never deployed where RevenueCat could reach it.
//
// Auth: RevenueCat sends the Authorization header value configured in its
// dashboard. We compare it constant-time against REVENUECAT_WEBHOOK_AUTH_KEY.
// Deployed with verify_jwt=false (webhooks carry no Supabase user JWT).

import { createClient } from "jsr:@supabase/supabase-js@2";
import { isUuid, constantTimeEqual, eventIsNewer } from "../_shared/validation.ts";

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

// Comparaison à temps constant sans fuite de longueur (implémentation
// hachée dans _shared/validation.ts — l'ancien safeEqual renvoyait tôt
// quand les longueurs différaient).

// Map a RevenueCat product_id to a Purrly tier (product IDs embed the tier name).
function tierFromProduct(productId: string | undefined): string {
  const p = (productId ?? "").toLowerCase();
  if (p.includes("pro")) return "pro";
  if (p.includes("family")) return "family";
  if (p.includes("premium")) return "premium";
  return "free";
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const authKey = Deno.env.get("REVENUECAT_WEBHOOK_AUTH_KEY");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!authKey || !supabaseUrl || !serviceKey) {
    return json({ error: "Server not configured." }, 500);
  }

  const authHeader = req.headers.get("Authorization") ?? "";
  if (!(await constantTimeEqual(authHeader, authKey))) {
    return json({ error: "Unauthorized" }, 401);
  }

  let event: Record<string, any> | undefined;
  try {
    const body = await req.json();
    event = body?.event;
  } catch {
    return json({ error: "Invalid JSON body" }, 400);
  }
  if (!event || !event.type || !event.app_user_id) {
    return json({ error: "Invalid payload" }, 400);
  }

  const appUserId: string = event.app_user_id;
  const type: string = event.type;

  // M4 : identifiants non-UUID ($RCAnonymousID:…) → 22P02 côté Postgres →
  // HTTP 500 → RevenueCat rejoue indéfiniment. On ignore proprement.
  if (!isUuid(appUserId)) {
    console.log(JSON.stringify({ service: "revenuecat", msg: "ignored non-uuid app_user_id", type }));
    return json({ received: true, ignored: true }, 200);
  }

  // M4 : garde d'ordre temporel — un RENEWAL livré en retard ne doit pas
  // réactiver un abonnement déjà expiré par un événement plus récent.
  const eventMs: number | undefined =
    typeof event.event_timestamp_ms === "number" ? event.event_timestamp_ms
    : typeof event.purchased_at_ms === "number" ? event.purchased_at_ms
    : undefined;

  // Compute the new subscription state from the event.
  let tier: string;
  let expiry: string | null;

  switch (type) {
    case "INITIAL_PURCHASE":
    case "RENEWAL":
    case "UNCANCELLATION":
    case "PRODUCT_CHANGE":
    case "NON_RENEWING_PURCHASE":
    case "CANCELLATION": // access persists until expiry; expiry drives the gate
    case "BILLING_ISSUE": {
      tier = tierFromProduct(event.product_id);
      expiry = event.expiration_at_ms
        ? new Date(Number(event.expiration_at_ms)).toISOString()
        : null;
      break;
    }
    case "EXPIRATION": {
      tier = "free";
      expiry = null;
      break;
    }
    default: {
      // Unknown event type — do NOT overwrite subscription state.
      console.log(JSON.stringify({ service: "revenuecat", msg: "ignored event", type }));
      return json({ received: true, ignored: true }, 200);
    }
  }

  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  // Dernier événement traité pour cet utilisateur (stocké dans
  // last_revenuecat_event_ms) — refuse les événements plus anciens.
  const { data: prof } = await admin
    .from("profiles").select("last_revenuecat_event_ms").eq("id", appUserId).single();
  const lastMs = prof?.last_revenuecat_event_ms ?? 0;
  if (!eventIsNewer(lastMs, eventMs)) {
    console.log(JSON.stringify({
      service: "revenuecat", msg: "ignored stale event", type, app_user_id: appUserId, eventMs, lastMs,
    }));
    return json({ received: true, ignored: true, stale: true }, 200);
  }

  const { error: updateError } = await admin
    .from("profiles")
    .update({
      subscription_tier: tier,
      subscription_expiry: expiry,
      last_revenuecat_event_ms: eventMs ?? lastMs,
    })
    .eq("id", appUserId);

  if (updateError) {
    console.error("revenuecat-webhook db update failed:", updateError.message);
    return json({ error: "Database update failed" }, 500);
  }

  console.log(JSON.stringify({ service: "revenuecat", type, app_user_id: appUserId, tier }));
  return json({ received: true, tier }, 200);
});
