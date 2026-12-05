// device-login-admin-create — PC crea challenge audience=admin (TTL ~90s).
// DRAFT locale: NON deploy senza autorizzazione. Separato dal create studente.
// Secrets: DEVICE_LOGIN_PEPPER obbligatorio.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

const TTL_MS = 90_000;
const RATE_LIMIT_PER_IP = 8;
const RATE_WINDOW_MS = 10 * 60_000;

function json(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function randomSecret(): string {
  const buf = new Uint8Array(32);
  crypto.getRandomValues(buf);
  return Array.from(buf, (b) => b.toString(16).padStart(2, "0")).join("");
}

async function sha256Hex(value: string): Promise<string> {
  const data = new TextEncoder().encode(value);
  const digest = await crypto.subtle.digest("SHA-256", data);
  return Array.from(new Uint8Array(digest), (b) =>
    b.toString(16).padStart(2, "0"),
  ).join("");
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return json({ ok: false, error: "Method not allowed" }, 405);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const pepper = Deno.env.get("DEVICE_LOGIN_PEPPER");
  if (!supabaseUrl || !serviceRoleKey || !pepper) {
    return json({ ok: false, error: "Server misconfiguration" }, 500);
  }

  let userAgent: string | null = null;
  try {
    const body = await req.json() as { userAgent?: string };
    userAgent = body.userAgent?.slice(0, 240) ?? null;
  } catch {
    // body opzionale
  }

  const fwd = req.headers.get("x-forwarded-for")?.split(",")[0]?.trim() ??
    req.headers.get("cf-connecting-ip") ??
    "unknown";
  const clientIpHash = await sha256Hex(`${pepper}:ip:${fwd}`);

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const windowStart = new Date(Date.now() - RATE_WINDOW_MS).toISOString();
  const { count } = await admin
    .from("device_login_challenges")
    .select("id", { count: "exact", head: true })
    .eq("client_ip_hash", clientIpHash)
    .eq("audience", "admin")
    .gte("created_at", windowStart);

  if ((count ?? 0) >= RATE_LIMIT_PER_IP) {
    await admin.from("device_login_audit_events").insert({
      event_type: "admin_create_rate_limited",
      client_ip_hash: clientIpHash,
      audience: "admin",
      detail: `count=${count}`,
    });
    return json({ ok: false, error: "Too many requests" }, 429);
  }

  const id = crypto.randomUUID();
  const pcSecret = randomSecret();
  const pcSecretHash = await sha256Hex(`${pepper}:${pcSecret}`);
  const expiresAt = new Date(Date.now() + TTL_MS).toISOString();

  const { error } = await admin.from("device_login_challenges").insert({
    id,
    pc_secret_hash: pcSecretHash,
    status: "pending",
    expires_at: expiresAt,
    user_agent: userAgent,
    requester_label: userAgent,
    client_ip_hash: clientIpHash,
    session_mode: "standard",
    audience: "admin",
    student_user_id: null,
    admin_user_id: null,
  });

  if (error) {
    console.error("device-login-admin-create insert:", error);
    return json({ ok: false, error: "Unable to create challenge" }, 500);
  }

  await admin.from("device_login_audit_events").insert({
    event_type: "admin_create",
    challenge_id: id,
    client_ip_hash: clientIpHash,
    audience: "admin",
  });

  return json({
    ok: true,
    challengeId: id,
    pcSecret,
    expiresAt,
    qrPayload: id,
    audience: "admin",
    sessionMode: "standard",
  });
});
