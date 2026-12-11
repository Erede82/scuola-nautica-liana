// create-student-app-access — GATE K.12B.4
// Deploy: supabase functions deploy create-student-app-access --no-verify-jwt
// Dettagli: docs/STUDENT_APP_ACCESS_BACKOFFICE.md

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

type DeliveryMode = "email_invite" | "temporary_password";

type Body = {
  studentId?: string;
  email?: string;
  password?: string;
  /** Default: email_invite (segreteria invia link impostazione password). */
  deliveryMode?: DeliveryMode;
  /** Redirect Auth (es. …/?liana_auth=password_setup). */
  redirectTo?: string;
};

const STAFF_ROLES = new Set(["school_admin", "staff", "admin"]);

function jsonResponse(
  body: Record<string, unknown>,
  status = 200,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function generateTemporaryPassword(): string {
  const buf = new Uint8Array(18);
  crypto.getRandomValues(buf);
  const core = Array.from(buf, (b) => b.toString(16).padStart(2, "0")).join(
    "",
  );
  return `Tmp${core}Aa1`;
}

/** Trim + lowercase; validazione minima (formato non RFC-completa). */
function normalizeEmailInput(raw: string | undefined): string | null {
  const s = (raw ?? "").trim().toLowerCase();
  if (s.length < 3) return null;
  const at = s.indexOf("@");
  if (at <= 0 || at === s.length - 1) return null;
  const local = s.slice(0, at);
  const domain = s.slice(at + 1);
  if (!local.length || !domain.includes(".")) return null;
  return s;
}

function normalizeDeliveryMode(raw: unknown): DeliveryMode {
  if (raw === "temporary_password") return "temporary_password";
  return "email_invite";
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

async function findAuthUserIdByEmail(
  // deno-lint-ignore no-explicit-any
  supabaseAdmin: any,
  email: string,
): Promise<string | null> {
  // generateLink recovery non invia email; fallisce se l'utente non esiste.
  const { data, error } = await supabaseAdmin.auth.admin.generateLink({
    type: "recovery",
    email,
  });
  if (error) {
    const msg = (error.message ?? "").toLowerCase();
    if (
      msg.includes("not found") ||
      msg.includes("unable to find") ||
      msg.includes("user not found")
    ) {
      return null;
    }
    // Errore ambiguo: non bloccare la creazione (invite/create faranno da gate).
    console.error("findAuthUserIdByEmail generateLink:", error);
    return null;
  }
  const id = data?.user?.id;
  return typeof id === "string" && id.length > 0 ? id : null;
}

async function studentLinkedToAuthUser(
  // deno-lint-ignore no-explicit-any
  supabaseAdmin: any,
  userId: string,
): Promise<boolean> {
  const { data, error } = await supabaseAdmin
    .from("students")
    .select("id")
    .or(`user_id.eq.${userId},auth_user_id.eq.${userId}`)
    .limit(1);
  if (error) {
    console.error("studentLinkedToAuthUser:", error);
    return true; // fail-closed: non cancellare
  }
  return Array.isArray(data) && data.length > 0;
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
    console.error("create-student-app-access: missing env");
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

  const studentId = body.studentId?.trim();
  const emailNormalized = normalizeEmailInput(body.email);
  const deliveryMode = normalizeDeliveryMode(body.deliveryMode);
  const redirectTo = sanitizeRedirectTo(body.redirectTo);

  if (!studentId) {
    return jsonResponse({ success: false, error: "studentId is required" }, 400);
  }
  if (!emailNormalized) {
    return jsonResponse(
      { success: false, error: "Valid email is required" },
      400,
    );
  }

  const supabaseAdmin = createClient(supabaseUrl, serviceRoleKey, {
    auth: {
      autoRefreshToken: false,
      persistSession: false,
    },
  });

  // Anti-duplicato anagrafica: già collegata → stop.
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
  const linkedId =
    (typeof studentRow.user_id === "string" && studentRow.user_id.trim()) ||
    (typeof studentRow.auth_user_id === "string" &&
      studentRow.auth_user_id.trim()) ||
    "";
  if (linkedId) {
    return jsonResponse(
      {
        success: false,
        error: "Questa anagrafica ha già un accesso app attivo.",
      },
      409,
    );
  }

  // Anti-duplicato Auth: email già registrata → stop senza delete/unlink collaterali.
  const existingAuth = await findAuthUserIdByEmail(
    supabaseAdmin,
    emailNormalized,
  );
  if (existingAuth) {
    return jsonResponse(
      {
        success: false,
        error:
          "Questa email è già registrata per un altro account. Usa un indirizzo diverso.",
        emailSent: false,
      },
      409,
    );
  }

  let newUserId: string;
  let temporaryPassword: string | undefined;
  let emailSent = false;
  let createdInThisRequest = false;

  if (deliveryMode === "email_invite") {
    const { data: invited, error: inviteError } = await supabaseAdmin.auth.admin
      .inviteUserByEmail(emailNormalized, {
        redirectTo,
      });

    if (inviteError || !invited?.user?.id) {
      console.error("admin.inviteUserByEmail:", inviteError);
      return jsonResponse(
        {
          success: false,
          error:
            inviteError?.message ??
            "Invito non inviato (email già esistente o SMTP non configurato)",
          emailSent: false,
        },
        400,
      );
    }

    newUserId = invited.user.id;
    createdInThisRequest = true;
    emailSent = true;
  } else {
    temporaryPassword =
      body.password && body.password.length >= 8
        ? body.password
        : generateTemporaryPassword();

    const { data: created, error: createError } = await supabaseAdmin.auth.admin
      .createUser({
        email: emailNormalized,
        password: temporaryPassword,
        email_confirm: true,
      });

    if (createError || !created?.user?.id) {
      console.error("admin.createUser:", createError);
      return jsonResponse(
        {
          success: false,
          error:
            createError?.message ??
            "Unable to create auth user (email may already exist)",
          emailSent: false,
        },
        400,
      );
    }

    newUserId = created.user.id;
    createdInThisRequest = true;
  }

  const { error: linkError } = await supabaseAdmin.rpc(
    "link_student_app_access",
    {
      p_student_id: studentId,
      p_user_id: newUserId,
      p_email: emailNormalized,
    },
  );

  if (linkError) {
    console.error("link_student_app_access:", linkError);
    // Rollback Auth solo se creato ora e non già collegato altrove.
    if (createdInThisRequest) {
      const stillLinked = await studentLinkedToAuthUser(
        supabaseAdmin,
        newUserId,
      );
      if (!stillLinked) {
        try {
          await supabaseAdmin.auth.admin.deleteUser(newUserId);
        } catch (delErr) {
          console.error("cleanup deleteUser failed:", delErr);
        }
      }
    }
    return jsonResponse(
      {
        success: false,
        error: linkError.message ?? "Database link failed; auth user rolled back",
        emailSent: false,
      },
      422,
    );
  }

  const response: Record<string, unknown> = {
    success: true,
    studentId,
    userId: newUserId,
    email: emailNormalized,
    deliveryMode,
    emailSent,
  };
  if (deliveryMode === "temporary_password" && temporaryPassword) {
    response.temporaryPassword = temporaryPassword;
  }

  return jsonResponse(response);
});
