// student-auth-email — GATE K.12B.4
// Azioni staff: reinvio attivazione / recupero password via Auth (SMTP).
// Deploy: supabase functions deploy student-auth-email --no-verify-jwt
// Mai password in chiaro. Non dichiara inviato se il provider fallisce.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

type Action = "resend_activation" | "send_recovery";

type Body = {
  action?: Action;
  studentId?: string;
  redirectTo?: string;
};

const STAFF_ROLES = new Set(["school_admin", "staff", "admin"]);
const RATE_LIMIT_MS = 60_000;

/** Rate limit in-memory per isolate (best-effort su Edge). */
const lastSendByKey = new Map<string, number>();

function jsonResponse(
  body: Record<string, unknown>,
  status = 200,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

/** Staging/RC: solo app-rc (+ marker password_setup). Mai prod/nautica da questo gate. */
const DEFAULT_RC_REDIRECT =
  "https://app-rc.autoscuolaliana.it/?liana_auth=password_setup";

function sanitizeRedirectTo(raw: string | undefined): string {
  const s = (raw ?? "").trim();
  if (!s) return DEFAULT_RC_REDIRECT;
  try {
    const u = new URL(s);
    if (u.protocol !== "https:") return DEFAULT_RC_REDIRECT;
    if (u.hostname !== "app-rc.autoscuolaliana.it") return DEFAULT_RC_REDIRECT;
    return u.toString();
  } catch {
    return DEFAULT_RC_REDIRECT;
  }
}

function checkRateLimit(key: string): boolean {
  const now = Date.now();
  const prev = lastSendByKey.get(key) ?? 0;
  if (now - prev < RATE_LIMIT_MS) return false;
  lastSendByKey.set(key, now);
  return true;
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return jsonResponse({ success: false, error: "Method not allowed" }, 405);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    console.error("student-auth-email: missing env");
    return jsonResponse(
      { success: false, error: "Server misconfiguration" },
      500,
    );
  }

  const authHeader = req.headers.get("Authorization");
  if (!authHeader?.startsWith("Bearer ")) {
    return jsonResponse({ success: false, error: "Missing bearer token" }, 401);
  }

  const supabaseUser = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authHeader } },
  });

  const {
    data: { user: caller },
    error: callerError,
  } = await supabaseUser.auth.getUser();

  if (callerError || !caller) {
    return jsonResponse({ success: false, error: "Invalid token" }, 401);
  }

  const { data: roleRow, error: roleError } = await supabaseUser
    .from("school_user_roles")
    .select("role")
    .eq("user_id", caller.id)
    .maybeSingle();

  if (roleError) {
    console.error("school_user_roles:", roleError);
    return jsonResponse({ success: false, error: "Role check failed" }, 403);
  }

  const role = roleRow?.role as string | undefined;
  if (!role || !STAFF_ROLES.has(role)) {
    return jsonResponse(
      { success: false, error: "Forbidden: staff or school_admin required" },
      403,
    );
  }

  let body: Body;
  try {
    body = (await req.json()) as Body;
  } catch {
    return jsonResponse({ success: false, error: "Invalid JSON body" }, 400);
  }

  const action = body.action;
  const studentId = body.studentId?.trim();
  const redirectTo = sanitizeRedirectTo(body.redirectTo);

  if (action !== "resend_activation" && action !== "send_recovery") {
    return jsonResponse(
      { success: false, error: "action must be resend_activation or send_recovery" },
      400,
    );
  }
  if (!studentId) {
    return jsonResponse({ success: false, error: "studentId is required" }, 400);
  }

  const rateKey = `${caller.id}:${studentId}:${action}`;
  if (!checkRateLimit(rateKey)) {
    return jsonResponse(
      {
        success: false,
        error: "Troppe richieste. Attendi un minuto prima di reinviare.",
        emailSent: false,
      },
      429,
    );
  }

  const supabaseAdmin = createClient(supabaseUrl, serviceRoleKey, {
    auth: {
      autoRefreshToken: false,
      persistSession: false,
    },
  });

  const { data: studentRow, error: studentErr } = await supabaseAdmin
    .from("students")
    .select("id, user_id, auth_user_id, email")
    .eq("id", studentId)
    .maybeSingle();

  if (studentErr) {
    console.error("students lookup:", studentErr);
    return jsonResponse({ success: false, error: "Student lookup failed" }, 500);
  }
  if (!studentRow) {
    return jsonResponse({ success: false, error: "Student not found" }, 404);
  }

  const userId =
    (typeof studentRow.user_id === "string" && studentRow.user_id.trim()) ||
    (typeof studentRow.auth_user_id === "string" &&
      studentRow.auth_user_id.trim()) ||
    "";
  if (!userId) {
    return jsonResponse(
      {
        success: false,
        error: "Nessun accesso app collegato a questa anagrafica.",
        emailSent: false,
      },
      409,
    );
  }

  const { data: authUserData, error: authUserErr } = await supabaseAdmin.auth
    .admin.getUserById(userId);

  if (authUserErr || !authUserData?.user) {
    console.error("getUserById:", authUserErr);
    return jsonResponse(
      { success: false, error: "Utente Auth non trovato", emailSent: false },
      404,
    );
  }

  const authEmail = (authUserData.user.email ?? "").trim().toLowerCase();
  if (!authEmail || !authEmail.includes("@")) {
    return jsonResponse(
      { success: false, error: "Email Auth assente", emailSent: false },
      422,
    );
  }

  // Non creare un secondo utente: riusa sempre l’email Auth collegata.
  if (action === "resend_activation") {
    const confirmed = Boolean(authUserData.user.email_confirmed_at);
    if (confirmed) {
      // Account già attivo: invia recovery (stesso canale sicuro, no password).
      const recoverOk = await sendRecoverEmail({
        supabaseUrl,
        anonKey,
        email: authEmail,
        redirectTo,
      });
      if (!recoverOk.ok) {
        return jsonResponse(
          {
            success: false,
            error: recoverOk.error,
            emailSent: false,
          },
          recoverOk.status,
        );
      }
      return jsonResponse({
        success: true,
        action,
        email: authEmail,
        emailSent: true,
        note: "Account già confermato: inviata email di recupero password.",
      });
    }

    // Non confermato: reinvio signup/invite via GoTrue /resend.
    const resendOk = await sendResendSignup({
      supabaseUrl,
      anonKey,
      email: authEmail,
      redirectTo,
    });
    if (!resendOk.ok) {
      // Fallback recovery se /resend non applicabile.
      const recoverOk = await sendRecoverEmail({
        supabaseUrl,
        anonKey,
        email: authEmail,
        redirectTo,
      });
      if (!recoverOk.ok) {
        return jsonResponse(
          {
            success: false,
            error: resendOk.error ?? recoverOk.error,
            emailSent: false,
          },
          recoverOk.status,
        );
      }
      return jsonResponse({
        success: true,
        action,
        email: authEmail,
        emailSent: true,
        note: "Reinvio via recovery (resend signup non disponibile).",
      });
    }

    return jsonResponse({
      success: true,
      action,
      email: authEmail,
      emailSent: true,
    });
  }

  // send_recovery
  const recoverOk = await sendRecoverEmail({
    supabaseUrl,
    anonKey,
    email: authEmail,
    redirectTo,
  });
  if (!recoverOk.ok) {
    return jsonResponse(
      {
        success: false,
        error: recoverOk.error,
        emailSent: false,
      },
      recoverOk.status,
    );
  }

  return jsonResponse({
    success: true,
    action,
    email: authEmail,
    emailSent: true,
  });
});

async function sendRecoverEmail(args: {
  supabaseUrl: string;
  anonKey: string;
  email: string;
  redirectTo?: string;
}): Promise<{ ok: true } | { ok: false; error: string; status: number }> {
  const url = new URL(`${args.supabaseUrl}/auth/v1/recover`);
  if (args.redirectTo) {
    url.searchParams.set("redirect_to", args.redirectTo);
  }
  const res = await fetch(url.toString(), {
    method: "POST",
    headers: {
      apikey: args.anonKey,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({ email: args.email }),
  });
  if (!res.ok) {
    const text = await res.text().catch(() => "");
    console.error("recover failed:", res.status, text.slice(0, 200));
    const lower = text.toLowerCase();
    const rateLimited =
      res.status === 429 ||
      lower.includes("over_email_send_rate_limit") ||
      lower.includes("only request this after");
    return {
      ok: false,
      error: rateLimited
        ? "Troppe richieste email. Attendi circa un minuto e riprova."
        : res.status >= 500
        ? "Provider email non disponibile. Riprova più tardi."
        : "Invio recupero password non riuscito.",
      status: res.status >= 400 && res.status < 600 ? res.status : 502,
    };
  }
  return { ok: true };
}

async function sendResendSignup(args: {
  supabaseUrl: string;
  anonKey: string;
  email: string;
  redirectTo?: string;
}): Promise<{ ok: true } | { ok: false; error: string; status: number }> {
  const payload: Record<string, unknown> = {
    type: "signup",
    email: args.email,
  };
  if (args.redirectTo) {
    payload.options = { emailRedirectTo: args.redirectTo };
  }
  const res = await fetch(`${args.supabaseUrl}/auth/v1/resend`, {
    method: "POST",
    headers: {
      apikey: args.anonKey,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(payload),
  });
  if (!res.ok) {
    const text = await res.text().catch(() => "");
    console.error("resend signup failed:", res.status, text.slice(0, 200));
    const lower = text.toLowerCase();
    const rateLimited =
      res.status === 429 ||
      lower.includes("over_email_send_rate_limit") ||
      lower.includes("only request this after");
    return {
      ok: false,
      error: rateLimited
        ? "Troppe richieste email. Attendi circa un minuto e riprova."
        : "Reinvio attivazione non riuscito.",
      status: res.status >= 400 && res.status < 600 ? res.status : 502,
    };
  }
  return { ok: true };
}
