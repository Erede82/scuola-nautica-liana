// device-login-revoke — allievo autentico revoca UNA sessione PC.
// Soft: revoked_at (PC poll → signOut locale, iPhone resta connesso).
// Hard (best-effort): DELETE GoTrue session via auth_session_id se presente.
// Limite: l'access JWT già emesso resta valido fino a expiry naturale.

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

async function hardRevokeGoTrueSession(
  supabaseUrl: string,
  serviceRoleKey: string,
  userId: string,
  authSessionId: string,
): Promise<boolean> {
  try {
    const url =
      `${supabaseUrl}/auth/v1/admin/users/${userId}/sessions/${authSessionId}`;
    const res = await fetch(url, {
      method: "DELETE",
      headers: {
        Authorization: `Bearer ${serviceRoleKey}`,
        apikey: serviceRoleKey,
      },
    });
    // 200/204 ok; 404 già assente.
    return res.ok || res.status === 404;
  } catch {
    return false;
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
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return json({ ok: false, error: "Server misconfiguration" }, 500);
  }

  const authHeader = req.headers.get("Authorization");
  if (!authHeader?.startsWith("Bearer ")) {
    return json({ ok: false, error: "Missing bearer token" }, 401);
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

  let action: "list" | "revoke" | "status" = "list";
  let pcSessionId = "";
  try {
    const body = await req.json() as {
      action?: string;
      pcSessionId?: string;
    };
    if (body.action === "revoke") action = "revoke";
    if (body.action === "status") action = "status";
    pcSessionId = body.pcSessionId?.trim() ?? "";
  } catch {
    return json({ ok: false, error: "Invalid JSON" }, 400);
  }

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  if (action === "list") {
    const { data } = await admin
      .from("device_login_pc_sessions")
      .select("id,session_mode,expires_at,idle_expires_at,revoked_at,created_at")
      .eq("student_user_id", user.id)
      .or("audience.eq.student,audience.is.null")
      .is("admin_user_id", null)
      .is("revoked_at", null)
      .order("created_at", { ascending: false })
      .limit(20);
    const now = Date.now();
    const sessions = (data ?? []).filter((s) => {
      if (s.expires_at == null || s.idle_expires_at == null) return false;
      const exp = new Date(s.expires_at).getTime();
      const idle = new Date(s.idle_expires_at).getTime();
      return exp > now && idle > now;
    });
    return json({ ok: true, sessions });
  }

  if (action === "status") {
    if (!pcSessionId) {
      return json({ ok: false, error: "pcSessionId required" }, 400);
    }
    const { data: row } = await admin
      .from("device_login_pc_sessions")
      .select(
        "id,expires_at,idle_expires_at,revoked_at,student_user_id,admin_user_id,audience",
      )
      .eq("id", pcSessionId)
      .maybeSingle();
    if (!row) return json({ ok: false, error: "not_found" }, 404);
    // Status consultabile dal PC autenticato con quella sessione, o dal titolare.
    const aud = row.audience ?? "student";
    if (
      row.student_user_id !== user.id ||
      aud !== "student" ||
      row.admin_user_id != null
    ) {
      return json({ ok: false, error: "forbidden" }, 403);
    }
    const now = Date.now();
    const missingExpiry = row.expires_at == null || row.idle_expires_at == null;
    const expiredAbs = !missingExpiry &&
      new Date(row.expires_at).getTime() <= now;
    const idleExpired = !missingExpiry &&
      new Date(row.idle_expires_at).getTime() <= now;
    const revoked = row.revoked_at != null;
    const expired = missingExpiry || expiredAbs || idleExpired;
    return json({
      ok: true,
      active: !revoked && !expired,
      revoked,
      expired,
    });
  }

  if (!pcSessionId) {
    return json({ ok: false, error: "pcSessionId required" }, 400);
  }

  const { data: before } = await admin
    .from("device_login_pc_sessions")
    .select("id,auth_session_id,student_user_id,admin_user_id,audience")
    .eq("id", pcSessionId)
    .eq("student_user_id", user.id)
    .or("audience.eq.student,audience.is.null")
    .is("admin_user_id", null)
    .is("revoked_at", null)
    .maybeSingle();

  if (!before) {
    return json({ ok: false, error: "Unable to revoke" }, 409);
  }

  const { data: revoked } = await admin
    .from("device_login_pc_sessions")
    .update({ revoked_at: new Date().toISOString() })
    .eq("id", pcSessionId)
    .eq("student_user_id", user.id)
    .or("audience.eq.student,audience.is.null")
    .is("admin_user_id", null)
    .is("revoked_at", null)
    .select("id")
    .maybeSingle();

  if (!revoked) {
    return json({ ok: false, error: "Unable to revoke" }, 409);
  }

  let hardRevoke = false;
  if (before.auth_session_id) {
    hardRevoke = await hardRevokeGoTrueSession(
      supabaseUrl,
      serviceRoleKey,
      user.id,
      before.auth_session_id,
    );
  }

  await admin.from("device_login_audit_events").insert({
    event_type: hardRevoke ? "pc_session_revoked_hard" : "pc_session_revoked",
    student_user_id: user.id,
    detail: `${pcSessionId};hard=${hardRevoke}`,
  });

  return json({
    ok: true,
    revoked: true,
    hardRevoke,
    note: hardRevoke
      ? "Sessione GoTrue invalidata; access JWT può restare valido fino a expiry."
      : "Registry revocato; PC deve fare signOut al prossimo poll. Access JWT fino a expiry.",
  });
});
