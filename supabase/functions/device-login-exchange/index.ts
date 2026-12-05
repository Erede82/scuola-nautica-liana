// device-login-exchange — PC scambia id+pc_secret con sessione Auth ufficiale.
// Sequenza: admin.generateLink(magiclink) → verifyOtp → token solo al PC con secret.
// generateLink (Admin API) NON invia email. Anti-replay: consumo atomico approved→consumed.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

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
    const json = atob(padded);
    return JSON.parse(json) as Record<string, unknown>;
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
      "id,status,expires_at,pc_secret_hash,student_user_id,admin_user_id,session_mode,kiosk_ttl_minutes,audience",
    )
    .eq("id", challengeId)
    .maybeSingle();

  if (error || !row) {
    return json({ ok: false, error: "Challenge not found" }, 404);
  }

  const hash = await sha256Hex(`${pepper}:${pcSecret}`);
  if (hash !== row.pc_secret_hash) {
    await admin.from("device_login_audit_events").insert({
      event_type: "exchange_bad_secret",
      challenge_id: challengeId,
    });
    return json({ ok: false, error: "Invalid secret" }, 403);
  }

  // Gate audience: exchange studente non consuma challenge admin.
  const audience = row.audience ?? "student";
  if (audience !== "student" || row.admin_user_id != null) {
    await admin.from("device_login_audit_events").insert({
      event_type: "exchange_rejected_admin_audience",
      challenge_id: challengeId,
      detail: String(audience),
    });
    return json({ ok: false, error: "Not a student challenge" }, 403);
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
      .in("status", ["pending", "approved"]);
    return json({ ok: false, status: "expired" }, 410);
  }
  if (row.status === "pending") {
    return json({ ok: true, status: "pending" });
  }
  if (row.status !== "approved" || !row.student_user_id) {
    return json({ ok: false, error: `Challenge ${row.status}` }, 409);
  }

  const { data: student } = await admin
    .from("students")
    .select("registration_status")
    .eq("user_id", row.student_user_id)
    .maybeSingle();
  if (!student || student.registration_status !== "active") {
    return json({ ok: false, error: "Student not active" }, 403);
  }

  const { data: userData, error: userErr } = await admin.auth.admin.getUserById(
    row.student_user_id,
  );
  const email = userData?.user?.email;
  if (userErr || !email) {
    return json({ ok: false, error: "Unable to resolve user" }, 500);
  }

  // Consumo atomico PRIMA di emettere sessione (anti-replay / doppia exchange).
  const { data: consumed, error: consumeErr } = await admin
    .from("device_login_challenges")
    .update({
      status: "consumed",
      consumed_at: new Date().toISOString(),
    })
    .eq("id", challengeId)
    .eq("status", "approved")
    .or("audience.eq.student,audience.is.null")
    .is("admin_user_id", null)
    .select("id")
    .maybeSingle();

  if (consumeErr || !consumed) {
    return json({ ok: false, error: "Challenge already used" }, 409);
  }

  // Admin generateLink: crea link/OTP senza inviare email.
  const { data: linkData, error: linkErr } = await admin.auth.admin.generateLink({
    type: "magiclink",
    email,
  });
  if (linkErr || !linkData) {
    console.error("generateLink failed");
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

  // Preferire token_hash (non loggare né restituire magic link / OTP).
  const verifyPayload = tokenHash
    ? { type: "magiclink" as const, token_hash: tokenHash }
    : { type: "magiclink" as const, email, token: emailOtp! };

  // Client dedicato: verifyOtp/refresh non devono sostituire la session del
  // client admin (altrimenti gli INSERT service_role falliscono per RLS).
  const authClient = createClient(supabaseUrl, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const { data: sessionData, error: verifyErr } = await authClient.auth.verifyOtp(
    verifyPayload,
  );
  if (verifyErr || !sessionData.session) {
    console.error("verifyOtp failed");
    return json({ ok: false, error: "Unable to create session" }, 500);
  }

  const s = sessionData.session;
  if (s.user.id !== row.student_user_id) {
    console.error("session user mismatch");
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

  // Fail-closed: senza session_id GoTrue non possiamo legare tombstone/claim.
  if (!authSessionId) {
    try {
      await admin.auth.admin.signOut(accessToken, "global");
    } catch {
      // best-effort
    }
    await admin.from("device_login_audit_events").insert({
      event_type: "exchange_missing_session_id",
      challenge_id: challengeId,
      student_user_id: row.student_user_id,
    });
    return json({ ok: false, error: "Auth session_id missing" }, 500);
  }

  const refreshTokenHash = await sha256Hex(`${pepper}:rt:${refreshToken}`);

  // Idle 5m per ogni sessione QR-PC (standard + kiosk). school_kiosk resta OFF in UI.
  let idleExpiresAt: string = new Date(Date.now() + 5 * 60_000).toISOString();
  let pcSessionExpires: string;
  if (row.session_mode === "school_kiosk") {
    const mins = row.kiosk_ttl_minutes ?? 120;
    pcSessionExpires = new Date(Date.now() + mins * 60_000).toISOString();
  } else {
    // Tetto assoluto QR standard (anti-touch infinito). Nessun pairing postazione.
    pcSessionExpires = new Date(Date.now() + 12 * 60 * 60_000).toISOString();
  }

  // Fail-closed: non inserire mai sessioni PC senza scadenze obbligatorie.
  if (!pcSessionExpires || !idleExpiresAt) {
    return json({ ok: false, error: "expiry_required" }, 500);
  }

  // workstation_id opzionale da challenge.workstation_session_id
  let workstationId: string | null = null;
  const { data: challengeExtra } = await admin
    .from("device_login_challenges")
    .select("workstation_session_id")
    .eq("id", challengeId)
    .maybeSingle();
  if (challengeExtra?.workstation_session_id) {
    const { data: wsSess } = await admin
      .from("school_workstation_sessions")
      .select("workstation_id")
      .eq("id", challengeExtra.workstation_session_id)
      .maybeSingle();
    workstationId = wsSess?.workstation_id ?? null;
  }

  const { data: pcSession, error: pcInsErr } = await admin
    .from("device_login_pc_sessions")
    .insert({
      challenge_id: challengeId,
      audience: "student",
      student_user_id: row.student_user_id,
      admin_user_id: null,
      session_mode: row.session_mode,
      expires_at: pcSessionExpires,
      idle_expires_at: idleExpiresAt,
      last_seen_at: new Date().toISOString(),
      refresh_token_hash: refreshTokenHash,
      auth_session_id: authSessionId,
      workstation_id: workstationId,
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

  // Dopo insert riga, refresh finché il Hook aggiunge liana_pc (fail-closed).
  const requireClaim =
    (Deno.env.get("REQUIRE_LIANA_PC_CLAIM") ?? "true").toLowerCase() !==
      "false";
  let hasClaim = parseJwtPayload(accessToken)?.liana_pc === true;
  if (requireClaim && !hasClaim) {
    for (let i = 0; i < 5 && !hasClaim; i++) {
      const { data: refreshed, error: refErr } = await authClient.auth
        .refreshSession({
          refresh_token: refreshToken,
        });
      if (refErr || !refreshed.session) {
        break;
      }
      accessToken = refreshed.session.access_token;
      refreshToken = refreshed.session.refresh_token;
      expiresIn = refreshed.session.expires_in;
      tokenType = refreshed.session.token_type;
      hasClaim = parseJwtPayload(accessToken)?.liana_pc === true;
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
      event_type: "exchange_missing_liana_pc_claim",
      challenge_id: challengeId,
      student_user_id: row.student_user_id,
      detail: pcSession.id,
    });
    return json({ ok: false, error: "PC claim not issued" }, 500);
  }

  await admin.from("device_login_audit_events").insert({
    event_type: "exchange_consumed",
    challenge_id: challengeId,
    student_user_id: row.student_user_id,
    detail: pcSession.id,
  });

  // Solo al PC che ha dimostrato pc_secret. Nessun token al telefono.
  return json({
    ok: true,
    status: "consumed",
    session: {
      access_token: accessToken,
      refresh_token: refreshToken,
      expires_in: expiresIn,
      token_type: tokenType,
      user: { id: s.user.id },
    },
    pcSessionId: pcSession.id,
    sessionMode: row.session_mode,
    pcSessionExpiresAt: pcSessionExpires,
  });
});
