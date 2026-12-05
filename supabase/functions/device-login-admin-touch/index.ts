// device-login-admin-touch — prolunga idle su sessione PC audience=admin.
// Richiede claim liana_admin_pc + match auth_session_id + ownership admin_user_id.
// Idle 5m, hard cap expires_at. Non tocca sessioni studente.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

const IDLE_MS = 5 * 60_000;
const MIN_TOUCH_INTERVAL_MS = 20_000;
const ADMIN_QR_ROLES = new Set(["school_admin"]);

function json(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return json({ ok: false, error: "Method not allowed" }, 405);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return json({ ok: false, error: "Server misconfiguration" }, 500);
  }

  const authHeader = req.headers.get("Authorization");
  if (!authHeader?.startsWith("Bearer ")) {
    return json({ ok: false, error: "Missing bearer token" }, 401);
  }

  let pcSessionId = "";
  try {
    const body = await req.json() as { pcSessionId?: string };
    pcSessionId = body.pcSessionId?.trim() ?? "";
  } catch {
    return json({ ok: false, error: "Invalid JSON" }, 400);
  }
  if (!pcSessionId) {
    return json({ ok: false, error: "pcSessionId required" }, 400);
  }

  const userClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authHeader } },
  });
  const {
    data: { user },
    error: userErr,
  } = await userClient.auth.getUser();
  if (userErr || !user) {
    return json({ ok: false, error: "Invalid token" }, 401);
  }

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const { data: roles } = await admin
    .from("school_user_roles")
    .select("role")
    .eq("user_id", user.id);
  if (!(roles ?? []).some((r: { role: string }) => ADMIN_QR_ROLES.has(r.role))) {
    return json({ ok: false, error: "forbidden" }, 403);
  }

  const { data: row } = await admin
    .from("device_login_pc_sessions")
    .select(
      "id,admin_user_id,audience,expires_at,idle_expires_at,revoked_at,last_seen_at,auth_session_id",
    )
    .eq("id", pcSessionId)
    .maybeSingle();

  if (
    !row ||
    row.audience !== "admin" ||
    row.admin_user_id !== user.id
  ) {
    return json({ ok: false, error: "forbidden" }, 403);
  }

  const jwtClaims = (() => {
    try {
      const raw = authHeader.slice("Bearer ".length).split(".")[1] ?? "";
      const b64 = raw.replace(/-/g, "+").replace(/_/g, "/");
      const pad = "=".repeat((4 - (b64.length % 4)) % 4);
      return JSON.parse(atob(b64 + pad)) as Record<string, unknown>;
    } catch {
      return {} as Record<string, unknown>;
    }
  })();
  const jwtSessionId = typeof jwtClaims.session_id === "string"
    ? jwtClaims.session_id
    : null;
  const jwtIsAdminPc = jwtClaims.liana_admin_pc === true ||
    jwtClaims.liana_admin_pc === "true";
  if (!jwtIsAdminPc || jwtClaims.liana_pc === true || jwtClaims.liana_pc === "true") {
    return json({ ok: false, error: "not_admin_pc_session" }, 403);
  }
  if (
    !jwtSessionId ||
    !row.auth_session_id ||
    jwtSessionId !== row.auth_session_id
  ) {
    return json({ ok: false, error: "session_mismatch" }, 403);
  }
  if (row.revoked_at != null) {
    return json({ ok: false, error: "revoked" }, 403);
  }
  if (row.expires_at == null || row.idle_expires_at == null) {
    return json({ ok: false, error: "missing_expiry" }, 403);
  }
  const now = Date.now();
  if (new Date(row.expires_at).getTime() <= now) {
    return json({ ok: false, error: "expired" }, 403);
  }
  if (new Date(row.idle_expires_at).getTime() <= now) {
    return json({ ok: false, error: "idle_expired" }, 403);
  }
  if (
    row.last_seen_at &&
    now - new Date(row.last_seen_at).getTime() < MIN_TOUCH_INTERVAL_MS
  ) {
    return json({
      ok: true,
      throttled: true,
      idleExpiresAt: row.idle_expires_at,
      expiresAt: row.expires_at,
    });
  }

  const hardCap = new Date(row.expires_at).getTime();
  const nextIdle = Math.min(now + IDLE_MS, hardCap);
  const idleIso = new Date(nextIdle).toISOString();
  const seenIso = new Date(now).toISOString();

  const { error: updErr } = await admin
    .from("device_login_pc_sessions")
    .update({ last_seen_at: seenIso, idle_expires_at: idleIso })
    .eq("id", pcSessionId)
    .eq("audience", "admin")
    .is("revoked_at", null);
  if (updErr) {
    return json({ ok: false, error: "touch_failed" }, 500);
  }

  await admin.from("device_login_audit_events").insert({
    event_type: "admin_pc_touch",
    admin_user_id: user.id,
    audience: "admin",
    detail: `pc=${pcSessionId};idle=${idleIso}`,
  });

  return json({
    ok: true,
    idleExpiresAt: idleIso,
    expiresAt: row.expires_at,
  });
});
