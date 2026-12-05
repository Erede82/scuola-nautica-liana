// device-login-admin-exchange — PC scambia id+pc_secret con sessione admin.
// Claim liana_admin_pc via Auth Hook (audience=admin). Monouso anti-replay.
// Rifiuta challenge studente e utenti senza school_admin attivo.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

const ADMIN_QR_ROLES = new Set(["school_admin"]);

function json(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

async function sha256Hex(value: string): Promise<string> {
  const data = new TextEncoder().encode(value);
  const digest = await crypto.subtle.digest("SHA-256", data);
  return Array.from(new Uint8Array(digest), (b) =>
    b.toString(16).padStart(2, "0"),
  ).join("");
}

function parseJwtPayload(token: string): Record<string, unknown> | null {
  try {
    const part = token.split(".")[1];
    if (!part) return null;
    const padded = part.replace(/-/g, "+").replace(/_/g, "/");
    return JSON.parse(atob(padded)) as Record<string, unknown>;
  } catch {
    return null;
  }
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

  let challengeId = "";
  let pcSecret = "";
  try {
    const body = await req.json() as {
      challengeId?: string;
      pcSecret?: string;
    };
    challengeId = body.challengeId?.trim() ?? "";
    pcSecret = body.pcSecret?.trim() ?? "";
  } catch {
    return json({ ok: false, error: "Invalid JSON" }, 400);
  }
  if (!challengeId || !pcSecret) {
    return json({ ok: false, error: "challengeId and pcSecret required" }, 400);
  }

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const { data: row, error } = await admin
    .from("device_login_challenges")
    .select(
      "id,status,expires_at,pc_secret_hash,admin_user_id,student_user_id,session_mode,audience",
    )
    .eq("id", challengeId)
    .maybeSingle();

  if (error || !row) {
    return json({ ok: false, error: "Challenge not found" }, 404);
  }

  const hash = await sha256Hex(`${pepper}:${pcSecret}`);
  if (hash !== row.pc_secret_hash) {
    await admin.from("device_login_audit_events").insert({
      event_type: "admin_exchange_bad_secret",
      challenge_id: challengeId,
      audience: "admin",
    });
    return json({ ok: false, error: "Invalid secret" }, 403);
  }

  if (row.audience !== "admin") {
    await admin.from("device_login_audit_events").insert({
      event_type: "admin_exchange_rejected_audience",
      challenge_id: challengeId,
      audience: "admin",
      detail: row.audience ?? "null",
    });
    return json({ ok: false, error: "Not an admin challenge" }, 403);
  }

  if (row.status === "consumed" || row.status === "cancelled") {
    return json({ ok: false, error: `Challenge ${row.status}` }, 409);
  }
  if (row.status === "denied") {
    return json({ ok: false, status: "denied" }, 403);
  }
  if (new Date(row.expires_at).getTime() <= Date.now()) {
    await admin
      .from("device_login_challenges")
      .update({ status: "expired" })
      .eq("id", challengeId)
      .eq("audience", "admin")
      .in("status", ["pending", "approved"]);
    return json({ ok: false, status: "expired" }, 410);
  }
  if (row.status === "pending") {
    return json({ ok: true, status: "pending", audience: "admin" });
  }
  if (row.status !== "approved" || !row.admin_user_id || row.student_user_id) {
    return json({ ok: false, error: `Challenge ${row.status}` }, 409);
  }

  // Re-check ruolo al momento dell'exchange (revoca ruolo post-approve → DENY).
  const { data: roles } = await admin
    .from("school_user_roles")
    .select("role")
    .eq("user_id", row.admin_user_id);
  const stillAdmin = (roles ?? []).some((r: { role: string }) =>
    ADMIN_QR_ROLES.has(r.role)
  );
  if (!stillAdmin) {
    await admin.from("device_login_audit_events").insert({
      event_type: "admin_exchange_rejected_role",
      challenge_id: challengeId,
      admin_user_id: row.admin_user_id,
      audience: "admin",
    });
    return json({ ok: false, error: "Admin role no longer valid" }, 403);
  }

  const { data: userData, error: userErr } = await admin.auth.admin.getUserById(
    row.admin_user_id,
  );
  const email = userData?.user?.email;
  if (userErr || !email) {
    return json({ ok: false, error: "Unable to resolve user" }, 500);
  }

  const { data: consumed, error: consumeErr } = await admin
    .from("device_login_challenges")
    .update({
      status: "consumed",
      consumed_at: new Date().toISOString(),
    })
    .eq("id", challengeId)
    .eq("audience", "admin")
    .eq("status", "approved")
    .select("id")
    .maybeSingle();

  if (consumeErr || !consumed) {
    return json({ ok: false, error: "Challenge already used" }, 409);
  }

  const { data: linkData, error: linkErr } = await admin.auth.admin.generateLink({
    type: "magiclink",
    email,
  });
  if (linkErr || !linkData) {
    console.error("admin generateLink failed");
    return json({ ok: false, error: "Unable to create auth link" }, 500);
  }

  const props = linkData.properties as {
    hashed_token?: string;
    email_otp?: string;
  } | undefined;
  const tokenHash = props?.hashed_token;
  const emailOtp = props?.email_otp;
  if (!tokenHash && !emailOtp) {
    return json({ ok: false, error: "Auth link missing token" }, 500);
  }

  const verifyPayload = tokenHash
    ? { type: "magiclink" as const, token_hash: tokenHash }
    : { type: "magiclink" as const, email, token: emailOtp! };

  const authClient = createClient(supabaseUrl, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const { data: sessionData, error: verifyErr } = await authClient.auth.verifyOtp(
    verifyPayload,
  );
  if (verifyErr || !sessionData.session) {
    console.error("admin verifyOtp failed");
    return json({ ok: false, error: "Unable to create session" }, 500);
  }

  const s = sessionData.session;
  if (s.user.id !== row.admin_user_id) {
    try {
      await admin.auth.admin.signOut(s.access_token, "local");
    } catch {
      // best-effort
    }
    return json({ ok: false, error: "Session user mismatch" }, 500);
  }

  let accessToken = s.access_token;
  let refreshToken = s.refresh_token;
  let expiresIn = s.expires_in;
  let tokenType = s.token_type;

  const jwtPayload = parseJwtPayload(accessToken);
  const authSessionId = typeof jwtPayload?.session_id === "string"
    ? jwtPayload.session_id
    : null;

  if (!authSessionId) {
    try {
      await admin.auth.admin.signOut(accessToken, "global");
    } catch {
      // best-effort
    }
    await admin.from("device_login_audit_events").insert({
      event_type: "admin_exchange_missing_session_id",
      challenge_id: challengeId,
      admin_user_id: row.admin_user_id,
      audience: "admin",
    });
    return json({ ok: false, error: "Auth session_id missing" }, 500);
  }

  // Una sola sessione admin attiva per utente: revoca le precedenti.
  await admin
    .from("device_login_pc_sessions")
    .update({ revoked_at: new Date().toISOString() })
    .eq("audience", "admin")
    .eq("admin_user_id", row.admin_user_id)
    .is("revoked_at", null);

  const refreshTokenHash = await sha256Hex(`${pepper}:rt:${refreshToken}`);
  const idleExpiresAt = new Date(Date.now() + 5 * 60_000).toISOString();
  const pcSessionExpires = new Date(Date.now() + 12 * 60 * 60_000).toISOString();

  const { data: pcSession, error: pcInsErr } = await admin
    .from("device_login_pc_sessions")
    .insert({
      challenge_id: challengeId,
      audience: "admin",
      admin_user_id: row.admin_user_id,
      student_user_id: null,
      session_mode: "standard",
      expires_at: pcSessionExpires,
      idle_expires_at: idleExpiresAt,
      last_seen_at: new Date().toISOString(),
      refresh_token_hash: refreshTokenHash,
      auth_session_id: authSessionId,
    })
    .select("id")
    .maybeSingle();

  if (pcInsErr || !pcSession?.id) {
    try {
      await admin.auth.admin.signOut(accessToken, "global");
    } catch {
      // best-effort
    }
    return json({ ok: false, error: "Unable to register PC session" }, 500);
  }

  const requireClaim =
    (Deno.env.get("REQUIRE_LIANA_ADMIN_PC_CLAIM") ?? "true").toLowerCase() !==
      "false";
  let hasClaim = parseJwtPayload(accessToken)?.liana_admin_pc === true;
  if (requireClaim && !hasClaim) {
    for (let i = 0; i < 5 && !hasClaim; i++) {
      const { data: refreshed, error: refErr } = await authClient.auth
        .refreshSession({ refresh_token: refreshToken });
      if (refErr || !refreshed.session) break;
      accessToken = refreshed.session.access_token;
      refreshToken = refreshed.session.refresh_token;
      expiresIn = refreshed.session.expires_in;
      tokenType = refreshed.session.token_type;
      hasClaim = parseJwtPayload(accessToken)?.liana_admin_pc === true;
    }
  }

  if (requireClaim && !hasClaim) {
    await admin
      .from("device_login_pc_sessions")
      .update({ revoked_at: new Date().toISOString() })
      .eq("id", pcSession.id);
    try {
      await admin.auth.admin.signOut(accessToken, "global");
    } catch {
      // best-effort
    }
    await admin.from("device_login_audit_events").insert({
      event_type: "admin_exchange_missing_claim",
      challenge_id: challengeId,
      admin_user_id: row.admin_user_id,
      audience: "admin",
      detail: pcSession.id,
    });
    return json({ ok: false, error: "Admin PC claim not issued" }, 500);
  }

  // Non deve mai risultare claim studente.
  if (parseJwtPayload(accessToken)?.liana_pc === true) {
    await admin
      .from("device_login_pc_sessions")
      .update({ revoked_at: new Date().toISOString() })
      .eq("id", pcSession.id);
    try {
      await admin.auth.admin.signOut(accessToken, "global");
    } catch {
      // best-effort
    }
    return json({ ok: false, error: "Student claim leak" }, 500);
  }

  await admin.from("device_login_audit_events").insert({
    event_type: "admin_exchange_consumed",
    challenge_id: challengeId,
    admin_user_id: row.admin_user_id,
    audience: "admin",
    detail: pcSession.id,
  });

  return json({
    ok: true,
    status: "consumed",
    audience: "admin",
    session: {
      access_token: accessToken,
      refresh_token: refreshToken,
      expires_in: expiresIn,
      token_type: tokenType,
      user: { id: s.user.id },
    },
    pcSessionId: pcSession.id,
    sessionMode: "standard",
    pcSessionExpiresAt: pcSessionExpires,
  });
});
