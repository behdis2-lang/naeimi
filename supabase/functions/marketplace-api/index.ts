import { createClient } from "@supabase/supabase-js";
import { corsHeaders, jsonResponse, parseAllowedOrigins } from "./_shared/http.ts";

const ROUTES_NOT_READY = new Set([
  "/checkout/quote",
  "/checkout/create",
  "/orders/cancel",
  "/payments/verify",
  "/shipments/update",
  "/returns/create",
  "/refunds/create",
  "/inventory/adjust",
  "/inventory/transfer",
]);

Deno.serve(async (req: Request): Promise<Response> => {
  const origin = req.headers.get("origin") ?? "";
  const allowedOrigins = parseAllowedOrigins(Deno.env.get("ALLOWED_ORIGINS"));
  const cors = corsHeaders(origin, allowedOrigins);

  if (req.method === "OPTIONS") {
    if (origin && !allowedOrigins.includes(origin)) {
      return jsonResponse({ error: "ORIGIN_NOT_ALLOWED" }, 403);
    }
    return new Response(null, { status: 204, headers: cors });
  }

  if (origin && !allowedOrigins.includes(origin)) {
    return jsonResponse({ error: "ORIGIN_NOT_ALLOWED" }, 403, cors);
  }

  const url = new URL(req.url);
  if (req.method === "GET" && url.pathname === "/health") {
    return jsonResponse({ status: "ok", service: "marketplace-api", mode: "scaffold" }, 200, cors);
  }

  if (req.method !== "POST" || !ROUTES_NOT_READY.has(url.pathname)) {
    return jsonResponse({ error: "NOT_FOUND" }, 404, cors);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const authorization = req.headers.get("authorization");
  if (!supabaseUrl || !anonKey) {
    return jsonResponse({ error: "SERVER_CONFIGURATION_ERROR" }, 503, cors);
  }
  if (!authorization?.startsWith("Bearer ")) {
    return jsonResponse({ error: "AUTH_REQUIRED" }, 401, cors);
  }

  // Verify the caller's JWT with Supabase Auth. No service-role key is used.
  const supabase = createClient(supabaseUrl, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: authorization } },
  });
  const { data, error } = await supabase.auth.getUser();
  if (error || !data.user) {
    return jsonResponse({ error: "AUTH_REQUIRED" }, 401, cors);
  }

  // Deliberately fail closed until the matching transactional RPCs and role
  // checks have been implemented, reviewed, and tested against the migrations.
  return jsonResponse({
    error: "NOT_IMPLEMENTED",
    message: "This operation is disabled until the marketplace database contracts are verified.",
    request_id: crypto.randomUUID(),
  }, 501, cors);
});
