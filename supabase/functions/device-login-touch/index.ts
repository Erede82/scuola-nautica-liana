// device-login-touch — prolunga idle_expires_at dopo attività autenticata.
// Sessioni QR-PC: session_mode standard | school_kiosk (kiosk OFF in UI).
//
// Controlli:
// - Bearer JWT obbligatorio (nessun touch anonimo).
// - Claim liana_pc + match auth_session_id (iPhone stesso utente → 403).
// - Solo sessioni PC attive del chiamante (student_user_id = user.id).
// - Rifiuta se revoked / expires_at scaduto / idle già scaduto.
// - Nuovo idle = min(now+5m, expires_at) — non supera il tetto assoluto.
// - Rate limit: 1 touch / 20s per sessione (anti-spam; non prova umana).
//
// Touch richiede Bearer JWT PC (liana_pc) + match auth_session_id + ownership.
// Polling/heartbeat/refresh JWT NON chiamano questo endpoint da soli:
// il client lo invoca solo da noteActivity (pointer) o «Continua a studiare».
//
// LIMITE DOCUMENTATO: un client compromesso può inviare touch automatici e
// mantenere viva la sessione fino a expires_at (standard 12h / kiosk TTL).
// Il backend non distingue attività umana da bot. Il confine di sicurezza
// assoluto è expires_at + revoca + predicato device_login_access_allowed().

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

const IDLE_MS = 5 * 60_000;
const MIN_TOUCH_INTERVAL_MS = 20_000;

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

  // Fail-closed: se il predicato nega, non allungare.
  const { data: allowed, error: allowErr } = await userClient.rpc(
    "device_login_access_allowed",
  );
  if (allowErr || allowed !== true) {
    return json({ ok: false, error: "access_denied" }, 403);
  }

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const { data: row } = await admin
    .from("device_login_pc_sessions")
    .select(
      "id,student_user_id,admin_user_id,audience,session_mode,expires_at,idle_expires_at,revoked_at,last_seen_at,workstation_id,auth_session_id",
    )
    .eq("id", pcSessionId)
    .maybeSingle();

  const rowAudience = row?.audience ?? "student";
  if (
    !row ||
    row.student_user_id !== user.id ||
    rowAudience !== "student" ||
    row.admin_user_id != null
  ) {
    return json({ ok: false, error: "forbidden" }, 403);
  }

  // Solo la sessione Auth PC (non l'iPhone dello stesso utente) può toccare idle.
  const jwtClaims = (() => {
    try {
      const raw = authHeader.slice("Bearer ".length).split(".")[1] ?? "";
      const b64 = raw.replace(/-/g, "+").replace(/_/g, "/");
      const pad = "=".repeat((4 - (b64.length % 4)) % 4);
      const jsonStr = atob(b64 + pad);
      return JSON.parse(jsonStr) as Record<string, unknown>;
    } catch {
      return {} as Record<string, unknown>;
    }
  })();
  const jwtSessionId = typeof jwtClaims.session_id === "string"
    ? jwtClaims.session_id
    : null;
  const jwtIsPc = jwtClaims.liana_pc === true || jwtClaims.liana_pc === "true";
  if (!jwtIsPc) {
    return json({ ok: false, error: "not_pc_session" }, 403);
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
  if (row.session_mode !== "school_kiosk" && row.session_mode !== "standard") {
    return json({ ok: false, error: "not_pc_session" }, 403);
  }
  if (row.expires_at == null || row.idle_expires_at == null) {
    return json({ ok: false, error: "missing_expiry" }, 403);
  }
  const now = Date.now();
  if (new Date(row.expires_at).getTime() <= now) {
    return json({ ok: false, error: "expired" }, 403);
  }
  if (new Date(row.idle_expires_at).getTime() <= now) {
    // Già scaduta per idle: non riaprire senza nuovo login.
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
    .update({
      last_seen_at: seenIso,
      idle_expires_at: idleIso,
    })
    .eq("id", pcSessionId)
    .is("revoked_at", null);
  if (updErr) {
    console.error("device-login-touch:", updErr);
    return json({ ok: false, error: "touch_failed" }, 500);
  }

  await admin.from("device_login_audit_events").insert({
    event_type: "pc_touch",
    student_user_id: user.id,
    detail: `pc=${pcSessionId};idle=${idleIso}`,
  });

  return json({
    ok: true,
    idleExpiresAt: idleIso,
    expiresAt: row.expires_at,
    hardCapDocumented:
      "Touch cannot exceed expires_at; automated clients may keep idle alive until hard TTL.",
  });
});
