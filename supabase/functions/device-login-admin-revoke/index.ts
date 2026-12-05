// device-login-admin-revoke — list/status/revoke sessioni PC audience=admin.
// Ownership: admin_user_id = JWT user. Soft revoke + hard GoTrue best-effort.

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

  const { data: roles } = await admin
    .from("school_user_roles")
    .select("role")
    .eq("user_id", user.id);
  if (!(roles ?? []).some((r: { role: string }) => ADMIN_QR_ROLES.has(r.role))) {
    return json({ ok: false, error: "forbidden" }, 403);
  }

  if (action === "list") {
    const { data } = await admin
      .from("device_login_pc_sessions")
      .select("id,session_mode,expires_at,idle_expires_at,revoked_at,created_at,audience")
      .eq("admin_user_id", user.id)
      .eq("audience", "admin")
      .is("revoked_at", null)
      .order("created_at", { ascending: false })
      .limit(20);
    return json({ ok: true, sessions: data ?? [], audience: "admin" });
  }

  if (!pcSessionId) {
    return json({ ok: false, error: "pcSessionId required" }, 400);
  }

  const { data: row } = await admin
    .from("device_login_pc_sessions")
    .select(
      "id,admin_user_id,audience,revoked_at,expires_at,idle_expires_at,auth_session_id",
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

  if (action === "status") {
    const now = Date.now();
    const active = row.revoked_at == null &&
      row.expires_at != null &&
      row.idle_expires_at != null &&
      new Date(row.expires_at).getTime() > now &&
      new Date(row.idle_expires_at).getTime() > now;
    return json({ ok: true, active, audience: "admin" });
  }

  if (row.revoked_at != null) {
    return json({ ok: true, status: "already_revoked", audience: "admin" });
  }

  const { data: revoked } = await admin
    .from("device_login_pc_sessions")
    .update({ revoked_at: new Date().toISOString() })
    .eq("id", pcSessionId)
    .eq("audience", "admin")
    .eq("admin_user_id", user.id)
    .is("revoked_at", null)
    .select("id,auth_session_id")
    .maybeSingle();

  if (!revoked) {
    return json({ ok: false, error: "revoke_failed" }, 409);
  }

  let hard = false;
  if (revoked.auth_session_id) {
    hard = await hardRevokeGoTrueSession(
      supabaseUrl,
      serviceRoleKey,
      user.id,
      revoked.auth_session_id,
    );
  }

  await admin.from("device_login_audit_events").insert({
    event_type: "admin_pc_revoke",
    admin_user_id: user.id,
    audience: "admin",
    detail: `pc=${pcSessionId};hard=${hard}`,
  });

  return json({ ok: true, status: "revoked", hardRevoke: hard, audience: "admin" });
});
