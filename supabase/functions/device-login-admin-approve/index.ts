// device-login-admin-approve — school_admin conferma challenge audience=admin.
// MFA TOTP (aal2 + amr totp recente) verificata dal JWT server-side.
// Non si fida di role/aal2 nel body client. Ruoli solo da school_user_roles.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

/** Finestra massima (s) per step-up TOTP vincolato al flusso approve. */
const MFA_TOTP_MAX_AGE_SEC = 5 * 60;

/** Solo school_admin (fonte school_user_roles). Staff/instructor/student: DENY. */
const ADMIN_QR_ROLES = new Set(["school_admin"]);

function json(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function parseJwtPayload(token: string): Record<string, unknown> | null {
  try {
    const part = token.split(".")[1];
    if (!part) return null;
    const padded = part.replace(/-/g, "+").replace(/_/g, "/");
    const jsonStr = atob(padded);
    return JSON.parse(jsonStr) as Record<string, unknown>;
  } catch {
    return null;
  }
}

function mfaTotpOk(claims: Record<string, unknown>, nowSec: number): {
  ok: boolean;
  reason?: string;
} {
  const aal = claims.aal;
  if (aal !== "aal2") {
    return { ok: false, reason: "aal2_required" };
  }
  const amr = claims.amr;
  if (!Array.isArray(amr)) {
    return { ok: false, reason: "amr_missing" };
  }
  let totpTs: number | null = null;
  for (const entry of amr) {
    if (!entry || typeof entry !== "object") continue;
    const e = entry as Record<string, unknown>;
    const method = String(e.method ?? "");
    if (method === "totp" || method === "mfa/totp") {
      const ts = typeof e.timestamp === "number"
        ? e.timestamp
        : typeof e.timestamp === "string"
        ? Number(e.timestamp)
        : NaN;
      if (Number.isFinite(ts)) {
        totpTs = Math.max(totpTs ?? 0, ts);
      }
    }
  }
  if (totpTs == null) {
    return { ok: false, reason: "totp_amr_required" };
  }
  // timestamp amr è tipicamente epoch secondi.
  const age = nowSec - totpTs;
  if (age < 0 || age > MFA_TOTP_MAX_AGE_SEC) {
    return { ok: false, reason: "totp_stale" };
  }
  return { ok: true };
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
  const accessToken = authHeader.slice("Bearer ".length).trim();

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

  let challengeId = "";
  let decision: "approve" | "deny" | "inspect" = "approve";
  try {
    const body = await req.json() as {
      challengeId?: string;
      decision?: string;
      // Ignorati deliberatamente: role / aal2 / mfa dal client non autorizzano.
      role?: unknown;
      aal2?: unknown;
      mfaVerified?: unknown;
    };
    challengeId = body.challengeId?.trim() ?? "";
    if (body.decision === "deny") decision = "deny";
    if (body.decision === "inspect") decision = "inspect";
  } catch {
    return json({ ok: false, error: "Invalid JSON" }, 400);
  }
  if (!challengeId) {
    return json({ ok: false, error: "challengeId required" }, 400);
  }

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  // Autorità: school_user_roles only.
  const { data: roles } = await admin
    .from("school_user_roles")
    .select("role")
    .eq("user_id", user.id);

  const roleList = (roles ?? []).map((r: { role: string }) => r.role);
  const isAuthorizedAdmin = roleList.some((r) => ADMIN_QR_ROLES.has(r));
  if (!isAuthorizedAdmin) {
    await admin.from("device_login_audit_events").insert({
      event_type: "admin_approve_rejected_role",
      challenge_id: challengeId,
      admin_user_id: user.id,
      audience: "admin",
      detail: roleList.join(",") || "none",
    });
    return json({
      ok: false,
      error: "Solo school_admin può confermare il gestionale",
    }, 403);
  }

  const jwtClaims = parseJwtPayload(accessToken) ?? {};
  const nowSec = Math.floor(Date.now() / 1000);
  // inspect: consente aal1 per preview; approve/deny richiedono MFA fresca.
  if (decision !== "inspect") {
    const mfa = mfaTotpOk(jwtClaims, nowSec);
    if (!mfa.ok) {
      await admin.from("device_login_audit_events").insert({
        event_type: "admin_approve_rejected_mfa",
        challenge_id: challengeId,
        admin_user_id: user.id,
        audience: "admin",
        detail: mfa.reason ?? "mfa_failed",
      });
      return json({
        ok: false,
        error: "MFA TOTP richiesta",
        code: mfa.reason ?? "mfa_required",
      }, 403);
    }
  }

  const { data: row, error } = await admin
    .from("device_login_challenges")
    .select(
      "id,status,expires_at,user_agent,requester_label,session_mode,audience,student_user_id,admin_user_id",
    )
    .eq("id", challengeId)
    .maybeSingle();

  if (error || !row) {
    return json({ ok: false, error: "Challenge not found" }, 404);
  }
  if (row.audience !== "admin") {
    await admin.from("device_login_audit_events").insert({
      event_type: "admin_approve_rejected_audience",
      challenge_id: challengeId,
      admin_user_id: user.id,
      audience: "admin",
      detail: row.audience ?? "null",
    });
    return json({
      ok: false,
      error: "Challenge non amministrativa",
    }, 403);
  }
  if (row.student_user_id != null) {
    return json({ ok: false, error: "Challenge identity invalid" }, 409);
  }

  if (new Date(row.expires_at).getTime() <= Date.now()) {
    if (row.status === "pending" || row.status === "approved") {
      await admin
        .from("device_login_challenges")
        .update({ status: "expired" })
        .eq("id", challengeId)
        .eq("audience", "admin")
        .in("status", ["pending", "approved"]);
    }
    return json({ ok: false, error: "Challenge expired", status: "expired" }, 410);
  }

  if (decision === "inspect") {
    if (row.status !== "pending") {
      return json({
        ok: false,
        error: `Challenge ${row.status}`,
        status: row.status,
      }, 409);
    }
    return json({
      ok: true,
      status: "pending",
      audience: "admin",
      requesterLabel: row.requester_label ?? row.user_agent,
      sessionMode: row.session_mode,
      expiresAt: row.expires_at,
      mfaRequired: true,
    });
  }

  if (row.status !== "pending") {
    return json({ ok: false, error: `Challenge ${row.status}` }, 409);
  }

  if (decision === "deny") {
    const { data: denied } = await admin
      .from("device_login_challenges")
      .update({ status: "denied", denied_at: new Date().toISOString() })
      .eq("id", challengeId)
      .eq("audience", "admin")
      .eq("status", "pending")
      .select("id")
      .maybeSingle();
    if (!denied) {
      return json({ ok: false, error: "Challenge already resolved" }, 409);
    }
    await admin.from("device_login_audit_events").insert({
      event_type: "admin_deny",
      challenge_id: challengeId,
      admin_user_id: user.id,
      audience: "admin",
    });
    return json({ ok: true, status: "denied", audience: "admin" });
  }

  // admin_user_id SOLO da JWT — mai dal body. Update atomico pending→approved.
  const { data: approved, error: updErr } = await admin
    .from("device_login_challenges")
    .update({
      status: "approved",
      admin_user_id: user.id,
      student_user_id: null,
      approved_at: new Date().toISOString(),
    })
    .eq("id", challengeId)
    .eq("audience", "admin")
    .eq("status", "pending")
    .is("student_user_id", null)
    .select("id")
    .maybeSingle();

  if (updErr || !approved) {
    return json({ ok: false, error: "Unable to approve (already used)" }, 409);
  }

  await admin.from("device_login_audit_events").insert({
    event_type: "admin_approve",
    challenge_id: challengeId,
    admin_user_id: user.id,
    audience: "admin",
  });

  return json({
    ok: true,
    status: "approved",
    audience: "admin",
    requesterLabel: row.requester_label ?? row.user_agent,
    sessionMode: row.session_mode,
  });
});
