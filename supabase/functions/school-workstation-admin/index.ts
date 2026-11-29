// school-workstation-admin — gestione postazioni PC scuola.
// LOCALE / PRONTA: NON deployare senza autorizzazione titolare.
// Staging target: bpnwxkhtyirivspbyabt. Produzione vietata.
// school_kiosk resta OFF finché non autorizzato.
//
// Azioni staff (Bearer + ruolo school_admin|admin|staff):
//   list | create | grant | revoke | status
// Azione browser (anon/Bearer opzionale, rate-limit IP):
//   claim — codice monouso → proof temporanea (una volta)
//
// Secrets: DEVICE_LOGIN_PEPPER, SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY.
// Nessuna service_role al client. Hash pepperati; codice/proof in chiaro mai persistiti.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

const STAFF_ROLES = new Set(["school_admin", "staff", "admin"]);
const GRANT_TTL_MS = 15 * 60_000;
const PROOF_TTL_MS = 180 * 24 * 60_000;
const CLAIM_RATE_LIMIT = 10;
const ADMIN_RATE_LIMIT = 30;
const RATE_WINDOW_MS = 10 * 60_000;
const CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

type Action =
  | "list"
  | "create"
  | "grant"
  | "revoke"
  | "status"
  | "claim";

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

function randomCode(len = 8): string {
  const buf = new Uint8Array(len);
  crypto.getRandomValues(buf);
  return Array.from(buf, (b) => CODE_ALPHABET[b % CODE_ALPHABET.length]).join(
    "",
  );
}

function randomProof(): string {
  const buf = new Uint8Array(32);
  crypto.getRandomValues(buf);
  return Array.from(buf, (b) => b.toString(16).padStart(2, "0")).join("");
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
  const pepper = Deno.env.get("DEVICE_LOGIN_PEPPER");
  if (!supabaseUrl || !anonKey || !serviceRoleKey || !pepper) {
    return json({ ok: false, error: "Server misconfiguration" }, 500);
  }

  let action: Action = "list";
  let label = "";
  let workstationId = "";
  let code = "";
  try {
    const body = await req.json() as {
      action?: string;
      label?: string;
      workstationId?: string;
      code?: string;
    };
    const a = (body.action ?? "list").trim().toLowerCase();
    if (
      a === "list" || a === "create" || a === "grant" || a === "revoke" ||
      a === "status" || a === "claim"
    ) {
      action = a;
    } else {
      return json({ ok: false, error: "Unknown action" }, 400);
    }
    label = body.label?.trim() ?? "";
    workstationId = body.workstationId?.trim() ?? "";
    code = (body.code ?? "").trim().toUpperCase();
  } catch {
    return json({ ok: false, error: "Invalid JSON" }, 400);
  }

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const fwd = req.headers.get("x-forwarded-for")?.split(",")[0]?.trim() ??
    req.headers.get("cf-connecting-ip") ??
    "unknown";
  const clientIpHash = await sha256Hex(`${pepper}:ip:${fwd}`);

  // ---- claim: browser senza ruolo staff ----
  if (action === "claim") {
    const windowStart = new Date(Date.now() - RATE_WINDOW_MS).toISOString();
    const { count } = await admin
      .from("device_login_audit_events")
      .select("id", { count: "exact", head: true })
      .eq("event_type", "ws_claim_attempt")
      .eq("client_ip_hash", clientIpHash)
      .gte("created_at", windowStart);
    if ((count ?? 0) >= CLAIM_RATE_LIMIT) {
      await admin.from("device_login_audit_events").insert({
        event_type: "ws_claim_rate_limited",
        client_ip_hash: clientIpHash,
        detail: `count=${count}`,
      });
      return json({ ok: false, error: "Too many requests" }, 429);
    }

    await admin.from("device_login_audit_events").insert({
      event_type: "ws_claim_attempt",
      client_ip_hash: clientIpHash,
    });

    if (!code || code.length < 6) {
      return json({ ok: false, error: "invalid_code" }, 400);
    }

    const codeHash = await sha256Hex(`${pepper}:wscode:${code}`);
    const { data: grant } = await admin
      .from("school_workstation_grants")
      .select("id,workstation_id,expires_at,consumed_at")
      .eq("code_hash", codeHash)
      .is("consumed_at", null)
      .maybeSingle();

    if (!grant) {
      await admin.from("device_login_audit_events").insert({
        event_type: "ws_claim_denied",
        client_ip_hash: clientIpHash,
        detail: "invalid_or_consumed",
      });
      return json({ ok: false, error: "invalid_code" }, 403);
    }
    if (new Date(grant.expires_at).getTime() <= Date.now()) {
      await admin.from("device_login_audit_events").insert({
        event_type: "ws_claim_denied",
        client_ip_hash: clientIpHash,
        detail: "expired",
      });
      return json({ ok: false, error: "code_expired" }, 410);
    }

    const { data: ws } = await admin
      .from("school_workstations")
      .select("id,label,status,revoked_at")
      .eq("id", grant.workstation_id)
      .maybeSingle();
    if (!ws || ws.status === "revoked" || ws.revoked_at != null) {
      return json({ ok: false, error: "workstation_revoked" }, 403);
    }

    const proof = randomProof();
    const proofHash = await sha256Hex(`${pepper}:ws:${proof}`);
    const proofExpires = new Date(Date.now() + PROOF_TTL_MS).toISOString();
    const nowIso = new Date().toISOString();

    const { data: consumed, error: consumeErr } = await admin
      .from("school_workstation_grants")
      .update({ consumed_at: nowIso })
      .eq("id", grant.id)
      .is("consumed_at", null)
      .select("id")
      .maybeSingle();
    if (consumeErr) {
      console.error("ws grant consume:", consumeErr);
      return json({ ok: false, error: "claim_failed" }, 500);
    }
    // Monouso: se un'altra richiesta ha già consumato, update non restituisce riga.
    if (!consumed?.id) {
      return json({ ok: false, error: "invalid_code" }, 403);
    }

    const { data: sess, error: sessErr } = await admin
      .from("school_workstation_sessions")
      .insert({
        workstation_id: ws.id,
        proof_hash: proofHash,
        expires_at: proofExpires,
      })
      .select("id")
      .maybeSingle();
    if (sessErr || !sess?.id) {
      console.error("ws session insert:", sessErr);
      return json({ ok: false, error: "claim_failed" }, 500);
    }

    await admin.from("device_login_audit_events").insert({
      event_type: "ws_claim_ok",
      client_ip_hash: clientIpHash,
      detail: `ws=${ws.id};sess=${sess.id}`,
    });

    return json({
      ok: true,
      workstationId: ws.id,
      label: ws.label,
      proof,
      expiresAt: proofExpires,
      workstationSessionId: sess.id,
    });
  }

  // ---- staff actions ----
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

  const { data: roleRow } = await userClient
    .from("school_user_roles")
    .select("role")
    .eq("user_id", user.id)
    .maybeSingle();
  const role = roleRow?.role as string | undefined;
  if (!role || !STAFF_ROLES.has(role)) {
    return json({ ok: false, error: "Forbidden: staff required" }, 403);
  }

  const windowStart = new Date(Date.now() - RATE_WINDOW_MS).toISOString();
  const { count: adminCount } = await admin
    .from("device_login_audit_events")
    .select("id", { count: "exact", head: true })
    .eq("event_type", "ws_admin_op")
    .eq("student_user_id", user.id)
    .gte("created_at", windowStart);
  if ((adminCount ?? 0) >= ADMIN_RATE_LIMIT) {
    return json({ ok: false, error: "Too many requests" }, 429);
  }

  async function audit(detail: string) {
    await admin.from("device_login_audit_events").insert({
      event_type: "ws_admin_op",
      student_user_id: user!.id,
      client_ip_hash: clientIpHash,
      detail,
    });
  }

  if (action === "list" || action === "status") {
    let query = admin
      .from("school_workstations")
      .select("id,label,status,created_at,expires_at,revoked_at,created_by")
      .order("created_at", { ascending: false })
      .limit(100);
    if (action === "status") {
      if (!workstationId) {
        return json({ ok: false, error: "workstationId required" }, 400);
      }
      query = query.eq("id", workstationId);
    }
    const { data: rows, error } = await query;
    if (error) {
      console.error("ws list:", error);
      return json({ ok: false, error: "list_failed" }, 500);
    }
    const ids = (rows ?? []).map((r) => r.id as string);
    const lastByWs = new Map<string, string>();
    if (ids.length > 0) {
      const { data: pc } = await admin
        .from("device_login_pc_sessions")
        .select("workstation_id,last_seen_at")
        .in("workstation_id", ids)
        .not("last_seen_at", "is", null)
        .order("last_seen_at", { ascending: false })
        .limit(500);
      for (const row of pc ?? []) {
        const wid = row.workstation_id as string | null;
        const seen = row.last_seen_at as string | null;
        if (!wid || !seen || lastByWs.has(wid)) continue;
        lastByWs.set(wid, seen);
      }
    }
    await audit(action);
    const workstations = (rows ?? []).map((r) => ({
      id: r.id,
      label: r.label,
      status: r.status,
      created_at: r.created_at,
      expires_at: r.expires_at,
      revoked_at: r.revoked_at,
      last_activity_at: lastByWs.get(r.id as string) ?? null,
    }));
    return json({ ok: true, workstations });
  }

  if (action === "create") {
    if (!label || label.length > 120) {
      return json({ ok: false, error: "label required" }, 400);
    }
    const { data: ws, error: wsErr } = await admin
      .from("school_workstations")
      .insert({
        label,
        status: "active",
        created_by: user.id,
      })
      .select("id,label,status,created_at")
      .maybeSingle();
    if (wsErr || !ws) {
      console.error("ws create:", wsErr);
      return json({ ok: false, error: "create_failed" }, 500);
    }
    const grantCode = randomCode();
    const codeHash = await sha256Hex(`${pepper}:wscode:${grantCode}`);
    const expiresAt = new Date(Date.now() + GRANT_TTL_MS).toISOString();
    const { error: gErr } = await admin.from("school_workstation_grants").insert({
      workstation_id: ws.id,
      code_hash: codeHash,
      expires_at: expiresAt,
      created_by: user.id,
    });
    if (gErr) {
      console.error("ws grant:", gErr);
      return json({ ok: false, error: "grant_failed" }, 500);
    }
    await audit(`create:${ws.id}`);
    return json({
      ok: true,
      workstation: {
        id: ws.id,
        label: ws.label,
        status: ws.status,
        created_at: ws.created_at,
        last_activity_at: null,
      },
      grant: {
        workstationId: ws.id,
        code: grantCode,
        expiresAt,
      },
    });
  }

  if (action === "grant") {
    if (!workstationId) {
      return json({ ok: false, error: "workstationId required" }, 400);
    }
    const { data: ws } = await admin
      .from("school_workstations")
      .select("id,status,revoked_at")
      .eq("id", workstationId)
      .maybeSingle();
    if (!ws || ws.status === "revoked" || ws.revoked_at != null) {
      return json({ ok: false, error: "workstation_not_active" }, 403);
    }
    const grantCode = randomCode();
    const codeHash = await sha256Hex(`${pepper}:wscode:${grantCode}`);
    const expiresAt = new Date(Date.now() + GRANT_TTL_MS).toISOString();
    const { error: gErr } = await admin.from("school_workstation_grants").insert({
      workstation_id: ws.id,
      code_hash: codeHash,
      expires_at: expiresAt,
      created_by: user.id,
    });
    if (gErr) {
      console.error("ws regrant:", gErr);
      return json({ ok: false, error: "grant_failed" }, 500);
    }
    await audit(`grant:${ws.id}`);
    return json({
      ok: true,
      grant: {
        workstationId: ws.id,
        code: grantCode,
        expiresAt,
      },
    });
  }

  if (action === "revoke") {
    if (!workstationId) {
      return json({ ok: false, error: "workstationId required" }, 400);
    }
    const nowIso = new Date().toISOString();
    const { data: ws } = await admin
      .from("school_workstations")
      .select("id,status,revoked_at")
      .eq("id", workstationId)
      .maybeSingle();
    if (!ws) {
      return json({ ok: false, error: "not_found" }, 404);
    }

    await admin.from("school_workstations").update({
      status: "revoked",
      revoked_at: nowIso,
    }).eq("id", workstationId);

    // Soft-revoke proof sessions della postazione.
    await admin.from("school_workstation_sessions").update({
      revoked_at: nowIso,
    }).eq("workstation_id", workstationId).is("revoked_at", null);

    // Soft-revoke sessioni PC collegate (tombstone).
    const { data: pcRows } = await admin
      .from("device_login_pc_sessions")
      .select("id,student_user_id,auth_session_id")
      .eq("workstation_id", workstationId)
      .is("revoked_at", null);

    await admin.from("device_login_pc_sessions").update({
      revoked_at: nowIso,
    }).eq("workstation_id", workstationId).is("revoked_at", null);

    let hardOk = 0;
    for (const row of pcRows ?? []) {
      const uid = row.student_user_id as string | null;
      const sid = row.auth_session_id as string | null;
      if (uid && sid) {
        if (
          await hardRevokeGoTrueSession(
            supabaseUrl,
            serviceRoleKey,
            uid,
            sid,
          )
        ) {
          hardOk++;
        }
      }
    }

    await audit(
      `revoke:${workstationId};pc=${pcRows?.length ?? 0};hard=${hardOk}`,
    );
    return json({
      ok: true,
      workstationId,
      revokedPcSessions: pcRows?.length ?? 0,
      hardRevoked: hardOk,
    });
  }

  return json({ ok: false, error: "Unhandled action" }, 400);
});
