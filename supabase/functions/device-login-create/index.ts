// device-login-create — PC crea challenge opaca (TTL ~90s).
// Deploy SOLO su staging/dev con autorizzazione. Service role solo server-side.
// Secrets: DEVICE_LOGIN_PEPPER (obbligatorio in staging/prod; fallback solo locale).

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
  let sessionMode: "standard" | "school_kiosk" = "standard";
  let kioskTtlMinutes: number | null = null;
  let workstationProof: string | null = null;
  try {
    const body = await req.json() as {
      userAgent?: string;
      sessionMode?: string;
      kioskTtlMinutes?: number;
      workstationProof?: string;
    };
    userAgent = body.userAgent?.slice(0, 240) ?? null;
    workstationProof = body.workstationProof?.trim() || null;
    if (body.sessionMode === "school_kiosk") {
      // Il solo flag client non autorizza: serve proof di postazione attiva.
      // school_kiosk resta OFF in UI; senza proof → 403.
      if (!workstationProof) {
        return json({
          ok: false,
          error: "workstationProof required for school_kiosk",
        }, 403);
      }
      sessionMode = "school_kiosk";
      const ttl = Number(body.kioskTtlMinutes ?? 120);
      kioskTtlMinutes = Number.isFinite(ttl)
        ? Math.min(480, Math.max(15, Math.floor(ttl)))
        : 120;
    }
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
    .gte("created_at", windowStart);

  if ((count ?? 0) >= RATE_LIMIT_PER_IP) {
    await admin.from("device_login_audit_events").insert({
      event_type: "create_rate_limited",
      client_ip_hash: clientIpHash,
      detail: `count=${count}`,
    });
    return json({ ok: false, error: "Too many requests" }, 429);
  }

  // school_kiosk: verifica proof contro school_workstation_sessions (se tabella presente).
  let workstationSessionId: string | null = null;
  if (sessionMode === "school_kiosk") {
    const proofHash = await sha256Hex(`${pepper}:ws:${workstationProof}`);
    const { data: wsRow } = await admin
      .from("school_workstation_sessions")
      .select("id,expires_at,revoked_at,workstation_id")
      .eq("proof_hash", proofHash)
      .maybeSingle();
    if (
      !wsRow ||
      wsRow.revoked_at != null ||
      (wsRow.expires_at && new Date(wsRow.expires_at).getTime() <= Date.now())
    ) {
      return json({ ok: false, error: "Invalid workstation proof" }, 403);
    }
    const { data: ws } = await admin
      .from("school_workstations")
      .select("id,status,revoked_at")
      .eq("id", wsRow.workstation_id)
      .maybeSingle();
    if (!ws || ws.status === "revoked" || ws.revoked_at != null) {
      return json({ ok: false, error: "Workstation revoked" }, 403);
    }
    workstationSessionId = wsRow.id;
  }

  const id = crypto.randomUUID();
  const pcSecret = randomSecret();
  const pcSecretHash = await sha256Hex(`${pepper}:${pcSecret}`);
  const expiresAt = new Date(Date.now() + TTL_MS).toISOString();

  // audience hardcoded student: questo endpoint non crea mai challenge admin.
  const { error } = await admin.from("device_login_challenges").insert({
    id,
    pc_secret_hash: pcSecretHash,
    status: "pending",
    expires_at: expiresAt,
    user_agent: userAgent,
    requester_label: userAgent,
    client_ip_hash: clientIpHash,
    session_mode: sessionMode,
    kiosk_ttl_minutes: kioskTtlMinutes,
    workstation_session_id: workstationSessionId,
    audience: "student",
    admin_user_id: null,
  });

  if (error) {
    console.error("device-login-create insert:", error);
    return json({ ok: false, error: "Unable to create challenge" }, 500);
  }

  await admin.from("device_login_audit_events").insert({
    event_type: "create",
    challenge_id: id,
    client_ip_hash: clientIpHash,
    detail: sessionMode,
  });

  return json({
    ok: true,
    challengeId: id,
    pcSecret,
    expiresAt,
    qrPayload: id,
    sessionMode,
    kioskTtlMinutes,
  });
});
