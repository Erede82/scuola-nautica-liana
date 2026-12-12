// create-student-app-access — GATE K.12B.4 / K.12B.12
// Deploy: supabase functions deploy create-student-app-access --no-verify-jwt
// Dettagli: docs/STUDENT_APP_ACCESS_BACKOFFICE.md

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import { sanitizePasswordSetupRedirect } from "../_shared/auth_redirect.ts";

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

type DeliveryMode = "email_invite" | "temporary_password";

type Body = {
  /** Default create. `precheck` = solo classificazione email, nessun Auth write. */
  action?: "create" | "precheck";
  studentId?: string;
  email?: string;
  password?: string;
  /** Default: email_invite (segreteria invia link impostazione password). */
  deliveryMode?: DeliveryMode;
  /** Redirect Auth (es. …/?liana_auth=password_setup). */
  redirectTo?: string;
};

type ConflictCode =
  | "STUDENT_ALREADY_LINKED"
  | "EMAIL_LINKED_STUDENT"
  | "EMAIL_SELF_REGISTERED"
  | "EMAIL_AUTH_UNLINKED"
  | "EMAIL_STAFF_CONFLICT"
  | "EMAIL_ORPHAN_ANAGRAFICA"
  | "EMAIL_LOOKUP_FAILED"
  | "LINK_FAILED_AFTER_INVITE";

const STAFF_ROLES = new Set(["school_admin", "staff", "admin"]);
const STAFF_CONFLICT_ROLES = new Set([
  "school_admin",
  "staff",
  "admin",
  "instructor",
]);

function jsonResponse(
  body: Record<string, unknown>,
  status = 200,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function conflictResponse(
  code: ConflictCode,
  error: string,
  extra: Record<string, unknown> = {},
  status = 409,
): Response {
  return jsonResponse(
    {
      success: false,
      available: false,
      code,
      error,
      emailSent: false,
      ...extra,
    },
    status,
  );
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

type AuthUserHit = {
  id: string;
  email: string | null;
  invitedAt: string | null;
  emailConfirmedAt: string | null;
};

/**
 * Lookup Auth per email senza side-effect su recovery_sent_at.
 * Usa Admin API filter + match esatto. Non usare generateLink(recovery).
 */
async function findAuthUserByEmail(
  supabaseUrl: string,
  serviceRoleKey: string,
  email: string,
): Promise<{ user: AuthUserHit | null; lookupFailed: boolean }> {
  const url =
    `${supabaseUrl}/auth/v1/admin/users?page=1&per_page=200&filter=${
      encodeURIComponent(email)
    }`;
  try {
    const res = await fetch(url, {
      headers: {
        Authorization: `Bearer ${serviceRoleKey}`,
        apikey: serviceRoleKey,
      },
    });
    if (!res.ok) {
      console.error("findAuthUserByEmail status:", res.status);
      return { user: null, lookupFailed: true };
    }
    const body = await res.json();
    const users = Array.isArray(body?.users)
      ? body.users
      : Array.isArray(body)
      ? body
      : [];
    for (const u of users) {
      const em = typeof u?.email === "string" ? u.email.trim().toLowerCase() : "";
      if (em === email && typeof u?.id === "string" && u.id.length > 0) {
        return {
          user: {
            id: u.id,
            email: em,
            invitedAt: typeof u.invited_at === "string" ? u.invited_at : null,
            emailConfirmedAt:
              typeof u.email_confirmed_at === "string"
                ? u.email_confirmed_at
                : null,
          },
          lookupFailed: false,
        };
      }
    }
    return { user: null, lookupFailed: false };
  } catch (e) {
    console.error("findAuthUserByEmail:", e);
    return { user: null, lookupFailed: true };
  }
}

type LinkedStudentRow = {
  id: string;
  first_name: string | null;
  last_name: string | null;
  user_id: string | null;
  auth_user_id: string | null;
  email: string | null;
  registration_status: string | null;
  onboarding_status: string | null;
};

async function findStudentsLinkedToAuthUser(
  // deno-lint-ignore no-explicit-any
  supabaseAdmin: any,
  userId: string,
): Promise<LinkedStudentRow[]> {
  const { data, error } = await supabaseAdmin
    .from("students")
    .select(
      "id, first_name, last_name, user_id, auth_user_id, email, registration_status, onboarding_status",
    )
    .or(`user_id.eq.${userId},auth_user_id.eq.${userId}`)
    .limit(5);
  if (error) {
    console.error("findStudentsLinkedToAuthUser:", error);
    throw new Error("student_link_lookup_failed");
  }
  return Array.isArray(data) ? data as LinkedStudentRow[] : [];
}

async function findStudentsByEmail(
  // deno-lint-ignore no-explicit-any
  supabaseAdmin: any,
  email: string,
  excludeStudentId?: string,
): Promise<LinkedStudentRow[]> {
  // Case-insensitive: students.email può non essere lowercased in INSERT anagrafica.
  const { data, error } = await supabaseAdmin
    .from("students")
    .select(
      "id, first_name, last_name, user_id, auth_user_id, email, registration_status, onboarding_status",
    )
    .ilike("email", email)
    .limit(10);
  if (error) {
    console.error("findStudentsByEmail:", error);
    throw new Error("student_email_lookup_failed");
  }
  const rows = (Array.isArray(data) ? data as LinkedStudentRow[] : []).filter(
    (r) => (r.email ?? "").trim().toLowerCase() === email,
  );
  if (!excludeStudentId) return rows;
  return rows.filter((r) => r.id !== excludeStudentId);
}

async function findRoleForAuthUser(
  // deno-lint-ignore no-explicit-any
  supabaseAdmin: any,
  userId: string,
): Promise<{ role: string | null; studentId: string | null }> {
  const { data, error } = await supabaseAdmin
    .from("school_user_roles")
    .select("role, student_id")
    .eq("user_id", userId)
    .maybeSingle();
  if (error) {
    console.error("findRoleForAuthUser:", error);
    throw new Error("role_lookup_failed");
  }
  return {
    role: typeof data?.role === "string" ? data.role : null,
    studentId: typeof data?.student_id === "string" ? data.student_id : null,
  };
}

function displayName(row: LinkedStudentRow): string {
  const n = `${row.first_name ?? ""} ${row.last_name ?? ""}`.trim();
  return n.length > 0 ? n : row.id;
}

function isLikelySelfRegistered(
  auth: AuthUserHit,
  student: LinkedStudentRow,
): boolean {
  // Privatista: signUp autonomo → di solito senza invited_at.
  if (auth.invitedAt) return false;
  const reg = (student.registration_status ?? "").toLowerCase();
  const onb = (student.onboarding_status ?? "").toLowerCase();
  if (reg.includes("pending") || onb.includes("pending")) return true;
  return auth.emailConfirmedAt != null;
}

type EmailClassification = {
  available: boolean;
  code?: ConflictCode;
  error?: string;
  authUserId?: string;
  linkedStudentId?: string;
  orphanStudentId?: string;
  role?: string;
  linkedStudentName?: string;
};

async function classifyEmailForAppAccess(
  // deno-lint-ignore no-explicit-any
  supabaseAdmin: any,
  supabaseUrl: string,
  serviceRoleKey: string,
  email: string,
  targetStudentId: string | undefined,
  targetAlreadyLinked: boolean,
): Promise<EmailClassification> {
  if (targetAlreadyLinked) {
    return {
      available: false,
      code: "STUDENT_ALREADY_LINKED",
      error: "Questa anagrafica ha già un accesso app attivo.",
    };
  }

  const { user: authUser, lookupFailed } = await findAuthUserByEmail(
    supabaseUrl,
    serviceRoleKey,
    email,
  );
  if (lookupFailed) {
    return {
      available: false,
      code: "EMAIL_LOOKUP_FAILED",
      error:
        "Verifica email non disponibile al momento. Riprova tra poco senza creare un nuovo accesso.",
    };
  }

  let emailPeers: LinkedStudentRow[] = [];
  try {
    emailPeers = await findStudentsByEmail(
      supabaseAdmin,
      email,
      targetStudentId,
    );
  } catch {
    return {
      available: false,
      code: "EMAIL_LOOKUP_FAILED",
      error:
        "Verifica anagrafica non disponibile al momento. Riprova tra poco.",
    };
  }

  const orphanPeer = emailPeers.find((r) => {
    const uid =
      (typeof r.user_id === "string" && r.user_id.trim()) ||
      (typeof r.auth_user_id === "string" && r.auth_user_id.trim()) ||
      "";
    return !uid;
  });
  const linkedPeer = emailPeers.find((r) => {
    const uid =
      (typeof r.user_id === "string" && r.user_id.trim()) ||
      (typeof r.auth_user_id === "string" && r.auth_user_id.trim()) ||
      "";
    return !!uid;
  });

  if (!authUser) {
    if (linkedPeer) {
      return {
        available: false,
        code: "EMAIL_LINKED_STUDENT",
        error:
          `Questa email risulta già sull’anagrafica di ${displayName(linkedPeer)}. ` +
          "Apri quella scheda invece di crearne una nuova.",
        linkedStudentId: linkedPeer.id,
        linkedStudentName: displayName(linkedPeer),
      };
    }
    if (orphanPeer) {
      return {
        available: false,
        code: "EMAIL_ORPHAN_ANAGRAFICA",
        error:
          `Esiste già un’anagrafica con questa email (${displayName(orphanPeer)}) ` +
          "senza accesso app collegato. Aprila invece di crearne una duplicata.",
        orphanStudentId: orphanPeer.id,
        linkedStudentId: orphanPeer.id,
        linkedStudentName: displayName(orphanPeer),
      };
    }
    return { available: true };
  }

  let roleInfo: { role: string | null; studentId: string | null };
  let linkedRows: LinkedStudentRow[];
  try {
    roleInfo = await findRoleForAuthUser(supabaseAdmin, authUser.id);
    linkedRows = await findStudentsLinkedToAuthUser(supabaseAdmin, authUser.id);
  } catch {
    return {
      available: false,
      code: "EMAIL_LOOKUP_FAILED",
      error:
        "Verifica account non disponibile al momento. Riprova tra poco.",
      authUserId: authUser.id,
    };
  }

  if (roleInfo.role && STAFF_CONFLICT_ROLES.has(roleInfo.role)) {
    return {
      available: false,
      code: "EMAIL_STAFF_CONFLICT",
      error:
        "Questa email appartiene a un account staff/scuola. " +
        "Usa un indirizzo diverso per l’allievo.",
      authUserId: authUser.id,
      role: roleInfo.role,
    };
  }

  const linked =
    linkedRows.find((r) => r.id !== targetStudentId) ?? linkedRows[0];
  if (linked && linked.id !== targetStudentId) {
    const selfReg = isLikelySelfRegistered(authUser, linked);
    return {
      available: false,
      code: selfReg ? "EMAIL_SELF_REGISTERED" : "EMAIL_LINKED_STUDENT",
      error: selfReg
        ? `Questa email è di un privatista già registrato in app (${displayName(linked)}). ` +
          "Apri quella anagrafica: non creare un secondo account e non inviamo una nuova email."
        : `Questa email è già collegata all’anagrafica di ${displayName(linked)}. ` +
          "Apri quella scheda. Nessuna email di attivazione è stata inviata.",
      authUserId: authUser.id,
      linkedStudentId: linked.id,
      linkedStudentName: displayName(linked),
      role: roleInfo.role ?? "student",
    };
  }

  if (linked && targetStudentId && linked.id === targetStudentId) {
    return {
      available: false,
      code: "STUDENT_ALREADY_LINKED",
      error: "Questa anagrafica ha già un accesso app attivo.",
      authUserId: authUser.id,
      linkedStudentId: linked.id,
      role: roleInfo.role ?? undefined,
    };
  }

  // Auth presente, nessuna anagrafica collegata (né target).
  return {
    available: false,
    code: "EMAIL_AUTH_UNLINKED",
    error:
      "Esiste già un account Auth con questa email, non collegato ad alcuna anagrafica. " +
      "Non viene creato un invito né un collegamento automatico. " +
      "Usa un’altra email oppure procedi con associazione manuale verificata.",
    authUserId: authUser.id,
    role: roleInfo.role ?? undefined,
    orphanStudentId: orphanPeer?.id,
    linkedStudentId: orphanPeer?.id,
    linkedStudentName: orphanPeer ? displayName(orphanPeer) : undefined,
  };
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

  const action = body.action === "precheck" ? "precheck" : "create";
  const studentId = body.studentId?.trim();
  const emailNormalized = normalizeEmailInput(body.email);
  const deliveryMode = normalizeDeliveryMode(body.deliveryMode);
  const redirectTo = sanitizePasswordSetupRedirect(body.redirectTo);

  // Precheck può omettere studentId (nuova pratica, prima dell’INSERT).
  if (action === "create" && !studentId) {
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

  let targetAlreadyLinked = false;
  if (studentId) {
    const { data: studentRow, error: studentErr } = await supabaseAdmin
      .from("students")
      .select("id, user_id, auth_user_id, email")
      .eq("id", studentId)
      .maybeSingle();

    if (studentErr) {
      console.error("students lookup:", studentErr);
      return jsonResponse(
        { success: false, error: "Student lookup failed" },
        500,
      );
    }
    if (!studentRow) {
      return jsonResponse({ success: false, error: "Student not found" }, 404);
    }
    const linkedId =
      (typeof studentRow.user_id === "string" && studentRow.user_id.trim()) ||
      (typeof studentRow.auth_user_id === "string" &&
        studentRow.auth_user_id.trim()) ||
      "";
    targetAlreadyLinked = !!linkedId;
  }

  const classification = await classifyEmailForAppAccess(
    supabaseAdmin,
    supabaseUrl,
    serviceRoleKey,
    emailNormalized,
    studentId,
    targetAlreadyLinked,
  );

  if (action === "precheck") {
    if (!classification.available) {
      return conflictResponse(
        classification.code ?? "EMAIL_LOOKUP_FAILED",
        classification.error ?? "Email non disponibile per nuovo accesso app.",
        {
          authUserId: classification.authUserId ?? null,
          linkedStudentId: classification.linkedStudentId ?? null,
          orphanStudentId: classification.orphanStudentId ?? null,
          linkedStudentName: classification.linkedStudentName ?? null,
          role: classification.role ?? null,
          email: emailNormalized,
        },
      );
    }
    return jsonResponse({
      success: true,
      available: true,
      emailSent: false,
      email: emailNormalized,
      code: null,
    });
  }

  // Create: riesegue classificazione (TOCTOU). Nessun auto-link Auth esistente.
  if (!classification.available) {
    return conflictResponse(
      classification.code ?? "EMAIL_LOOKUP_FAILED",
      classification.error ?? "Email non disponibile per nuovo accesso app.",
      {
        authUserId: classification.authUserId ?? null,
        linkedStudentId: classification.linkedStudentId ?? null,
        orphanStudentId: classification.orphanStudentId ?? null,
        linkedStudentName: classification.linkedStudentName ?? null,
        role: classification.role ?? null,
        email: emailNormalized,
      },
      classification.code === "EMAIL_LOOKUP_FAILED" ? 503 : 409,
    );
  }

  let newUserId: string;
  let temporaryPassword: string | undefined;
  let emailSent = false;
  let createdInThisRequest = false;
  let invitedInThisRequest = false;

  if (deliveryMode === "email_invite") {
    const { data: invited, error: inviteError } = await supabaseAdmin.auth.admin
      .inviteUserByEmail(emailNormalized, {
        redirectTo,
      });

    if (inviteError || !invited?.user?.id) {
      console.error("admin.inviteUserByEmail:", inviteError);
      const msg = (inviteError?.message ?? "").toLowerCase();
      if (
        msg.includes("already") ||
        msg.includes("registered") ||
        msg.includes("exists")
      ) {
        // Race: Auth creato tra precheck e invite.
        return conflictResponse(
          "EMAIL_AUTH_UNLINKED",
          "Questa email risulta già registrata in Auth (conflitto concorrente). " +
            "Nessuna email di attivazione è stata inviata da questa operazione. " +
            "Non colleghiamo automaticamente l’account.",
          { email: emailNormalized },
        );
      }
      return jsonResponse(
        {
          success: false,
          error:
            inviteError?.message ??
            "Invito non inviato (errore provider o configurazione)",
          emailSent: false,
          code: "INVITE_FAILED",
        },
        400,
      );
    }

    newUserId = invited.user.id;
    createdInThisRequest = true;
    invitedInThisRequest = true;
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
      const msg = (createError?.message ?? "").toLowerCase();
      if (
        msg.includes("already") ||
        msg.includes("registered") ||
        msg.includes("exists")
      ) {
        return conflictResponse(
          "EMAIL_AUTH_UNLINKED",
          "Questa email risulta già registrata in Auth (conflitto concorrente). " +
            "Nessuna password temporanea è stata creata. " +
            "Non colleghiamo automaticamente l’account.",
          { email: emailNormalized },
        );
      }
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
    // Invite già partito: non delete silenzioso e non mentire su emailSent.
    if (invitedInThisRequest) {
      return conflictResponse(
        "LINK_FAILED_AFTER_INVITE",
        "L’invito email risulta inviato, ma il collegamento all’anagrafica non è riuscito. " +
          "Non cancellare l’utente Auth: verifica manualmente prima di riprovare.",
        {
          authUserId: newUserId,
          email: emailNormalized,
          emailSent: true,
          detail: linkError.message ?? null,
        },
        422,
      );
    }
    // temporary_password: rollback Auth solo se creato ora e non già collegato.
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
        code: "LINK_FAILED",
      },
      422,
    );
  }

  const response: Record<string, unknown> = {
    success: true,
    available: true,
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
