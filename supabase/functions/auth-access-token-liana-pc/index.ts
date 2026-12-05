// Custom Access Token Hook — claim positivi per sessioni PC QR.
// Client non può impostare liana_pc / liana_admin_pc.
// audience=student → liana_pc; audience=admin → liana_admin_pc (mai entrambi).
// Errore Hook → nega emissione (fail-closed).
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import { Webhook } from "https://esm.sh/standardwebhooks@1.0.0";
function deny(message, status = 403) {
  return new Response(JSON.stringify({
    error: {
      message,
      http_code: status
    }
  }), {
    status,
    headers: {
      "Content-Type": "application/json"
    }
  });
}
Deno.serve(async (req)=>{
  if (req.method !== "POST") {
    return new Response("Method not allowed", {
      status: 405
    });
  }
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const hookSecretRaw = Deno.env.get("AUTH_HOOK_SECRET") ?? Deno.env.get("HOOK_CUSTOM_ACCESS_TOKEN_SECRET");
  if (!supabaseUrl || !serviceRoleKey || !hookSecretRaw) {
    return deny("hook_misconfigured", 500);
  }
  const payload = await req.text();
  const headers = Object.fromEntries(req.headers);
  try {
    const secret = hookSecretRaw.replace(/^v1,whsec_/, "");
    const wh = new Webhook(secret);
    wh.verify(payload, headers);
  } catch  {
    return deny("invalid_hook_signature", 401);
  }
  let body;
  try {
    body = JSON.parse(payload);
  } catch  {
    return deny("invalid_payload", 400);
  }
  const claims = {
    ...body.claims ?? {}
  };
  // Mai fidarsi di claim PC già presenti nel payload in ingresso.
  delete claims.liana_pc;
  delete claims.liana_pc_session_id;
  delete claims.liana_admin_pc;
  delete claims.liana_admin_pc_session_id;
  const sessionId = typeof claims.session_id === "string" && claims.session_id.length > 0 ? claims.session_id : null;
  if (!sessionId) {
    // Login ordinario / edge case senza session_id: non marcare PC.
    return Response.json({
      claims
    });
  }
  try {
    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: {
        autoRefreshToken: false,
        persistSession: false
      }
    });
    const { data: row, error } = await admin.from("device_login_pc_sessions").select("id,revoked_at,expires_at,idle_expires_at,session_mode,workstation_id,audience,student_user_id,admin_user_id").eq("auth_session_id", sessionId).order("created_at", {
      ascending: false
    }).limit(1).maybeSingle();
    if (error) {
      console.error("auth-hook pc lookup failed");
      return deny("pc_lookup_failed", 500);
    }
    if (!row) {
      // Nessuna riga PC → sessione personale/iPhone.
      return Response.json({
        claims
      });
    }
    const now = Date.now();
    const revoked = row.revoked_at != null;
    const expiresMs = row.expires_at != null ? new Date(row.expires_at).getTime() : NaN;
    const idleMs = row.idle_expires_at != null ? new Date(row.idle_expires_at).getTime() : NaN;
    const missingExpiry = row.expires_at == null || row.idle_expires_at == null || Number.isNaN(expiresMs) || Number.isNaN(idleMs);
    const expired = !missingExpiry && expiresMs <= now;
    const idleExpired = !missingExpiry && idleMs <= now;
    if (revoked || missingExpiry || expired || idleExpired) {
      // Fail-closed: NULL expiry o sessione PC morta → nessun nuovo access token.
      return deny("device_login_session_denied", 403);
    }
    const audience = row.audience ?? "student";
    if (audience === "admin") {
      if (row.admin_user_id == null || row.student_user_id != null) {
        return deny("device_login_admin_identity_invalid", 403);
      }
      // Solo claim admin — mai liana_pc su sessione gestionale.
      claims.liana_admin_pc = true;
      claims.liana_admin_pc_session_id = row.id;
      return Response.json({
        claims
      });
    }
    // student (default legacy)
    if (row.student_user_id == null || row.admin_user_id != null) {
      return deny("device_login_student_identity_invalid", 403);
    }
    claims.liana_pc = true;
    claims.liana_pc_session_id = row.id;
    return Response.json({
      claims
    });
  } catch (e) {
    console.error("auth-hook unexpected");
    return deny("hook_internal_error", 500);
  }
});
