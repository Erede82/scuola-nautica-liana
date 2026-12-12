// Allowlist redirect password_setup: solo host autorizzato per ambiente.
// Config: secret LIANA_AUTH_REDIRECT_HOST = app-rc… (staging) | nautica… (prod).
// Fallback: deriva dal project ref in SUPABASE_URL. Mai fidarsi del client.

const HOST_STAGING = "app-rc.autoscuolaliana.it";
const HOST_PROD = "nautica.autoscuolaliana.it";
const ALLOWED = new Set([HOST_STAGING, HOST_PROD]);

const MARKER_QUERY = "liana_auth=password_setup";

function canonicalRedirect(host: string): string {
  return `https://${host}/?${MARKER_QUERY}`;
}

/** Host consentito per questo progetto Edge (secret o fallback project-ref). */
export function resolveAuthRedirectHost(): string {
  const fromEnv = (Deno.env.get("LIANA_AUTH_REDIRECT_HOST") ?? "").trim()
    .toLowerCase();
  if (fromEnv && ALLOWED.has(fromEnv)) {
    return fromEnv;
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  if (supabaseUrl.includes("pklzvgpflvvuucdpzsga")) {
    return HOST_PROD;
  }
  if (supabaseUrl.includes("bpnwxkhtyirivspbyabt")) {
    return HOST_STAGING;
  }

  // Fail-closed: ambienti sconosciuti → staging RC (mai prod per errore).
  return HOST_STAGING;
}

/**
 * Ignora path/query arbitrari dal client: se l'host è allowlisted restituisce
 * solo l'URL canonico password_setup; altrimenti default ambiente.
 */
export function sanitizePasswordSetupRedirect(
  raw: string | undefined,
): string {
  const host = resolveAuthRedirectHost();
  const fallback = canonicalRedirect(host);
  const s = (raw ?? "").trim();
  if (!s) return fallback;
  try {
    const u = new URL(s);
    if (u.protocol !== "https:") return fallback;
    if (u.hostname.toLowerCase() !== host) return fallback;
    return fallback;
  } catch {
    return fallback;
  }
}
