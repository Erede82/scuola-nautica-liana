// device-login-approve — allievo autenticato conferma/annulla sul telefono.
// Blocca pending/disabled e account admin/staff (flusso solo studenti active).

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

  let challengeId = "";
  let decision: "approve" | "deny" | "inspect" = "approve";
  try {
    const body = await req.json() as {
      challengeId?: string;
      decision?: string;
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

  // Solo studenti con registration_status=active.
  const { data: student } = await admin
    .from("students")
    .select("id, registration_status, user_id")
    .eq("user_id", user.id)
    .maybeSingle();

  if (!student || student.registration_status !== "active") {
    await admin.from("device_login_audit_events").insert({
      event_type: "approve_rejected_student_status",
      challenge_id: challengeId,
      student_user_id: user.id,
      detail: student?.registration_status ?? "no_student_row",
    });
    return json({
      ok: false,
      error: "Solo allievi con iscrizione attiva possono confermare",
    }, 403);
  }

  // Nessun accesso admin tramite flusso studenti.
  const { data: roles } = await admin
    .from("school_user_roles")
    .select("role")
    .eq("user_id", user.id);

  const blocked = (roles ?? []).some((r: { role: string }) =>
    ["school_admin", "admin", "staff", "instructor"].includes(r.role)
  );
  if (blocked) {
    await admin.from("device_login_audit_events").insert({
      event_type: "approve_rejected_staff",
      challenge_id: challengeId,
      student_user_id: user.id,
    });
    return json({
      ok: false,
      error: "Flusso riservato agli allievi",
    }, 403);
  }

  const { data: row, error } = await admin
    .from("device_login_challenges")
    .select(
      "id,status,expires_at,user_agent,requester_label,session_mode,audience,admin_user_id",
    )
    .eq("id", challengeId)
    .maybeSingle();

  if (error || !row) {
    return json({ ok: false, error: "Challenge not found" }, 404);
  }

  // Non allargare: challenge admin non passano dal flusso studente.
  const audience = row.audience ?? "student";
  if (audience !== "student" || row.admin_user_id != null) {
    await admin.from("device_login_audit_events").insert({
      event_type: "approve_rejected_admin_audience",
      challenge_id: challengeId,
      student_user_id: user.id,
      detail: String(audience),
    });
    return json({
      ok: false,
      error: "Flusso riservato agli allievi",
    }, 403);
  }
  if (new Date(row.expires_at).getTime() <= Date.now()) {
    if (row.status === "pending" || row.status === "approved") {
      await admin
        .from("device_login_challenges")
        .update({ status: "expired" })
        .eq("id", challengeId)
        .in("status", ["pending", "approved"]);
    }
    return json({ ok: false, error: "Challenge expired", status: "expired" }, 410);
  }

  if (decision === "inspect") {
    if (row.status !== "pending") {
      return json({ ok: false, error: `Challenge ${row.status}`, status: row.status }, 409);
    }
    return json({
      ok: true,
      status: "pending",
      requesterLabel: row.requester_label ?? row.user_agent,
      sessionMode: row.session_mode,
      expiresAt: row.expires_at,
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
      .eq("status", "pending")
      .select("id")
      .maybeSingle();
    if (!denied) {
      return json({ ok: false, error: "Challenge already resolved" }, 409);
    }
    await admin.from("device_login_audit_events").insert({
      event_type: "deny",
      challenge_id: challengeId,
      student_user_id: user.id,
    });
    return json({ ok: true, status: "denied" });
  }

  // student_user_id SOLO da JWT — mai dal body. Update atomico pending→approved.
  const { data: approved, error: updErr } = await admin
    .from("device_login_challenges")
    .update({
      status: "approved",
      student_user_id: user.id,
      admin_user_id: null,
      approved_at: new Date().toISOString(),
    })
    .eq("id", challengeId)
    .eq("status", "pending")
    .or("audience.eq.student,audience.is.null")
    .is("admin_user_id", null)
    .select("id")
    .maybeSingle();

  if (updErr || !approved) {
    return json({ ok: false, error: "Unable to approve (already used)" }, 409);
  }

  await admin.from("device_login_audit_events").insert({
    event_type: "approve",
    challenge_id: challengeId,
    student_user_id: user.id,
  });

  return json({
    ok: true,
    status: "approved",
    requesterLabel: row.requester_label ?? row.user_agent,
    sessionMode: row.session_mode,
  });
});
