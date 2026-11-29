# APPLIED staging 2026-11-27 — touch standard
# (era DRAFT; ora in `supabase/functions/device-login-touch/` su bpnwxkhtyirivspbyabt v4)

Nella Edge `device-login-touch` attuale:

```ts
if (row.session_mode !== "school_kiosk") {
  return json({ ok: false, error: "not_kiosk" }, 403);
}
```

Sostituire con:

```ts
if (row.session_mode !== "school_kiosk" && row.session_mode !== "standard") {
  return json({ ok: false, error: "not_pc_session" }, 403);
}
```

Restano obbligatori: Bearer, `liana_pc`, match `auth_session_id`, non idle-scaduta,
`idle = min(now+15m, expires_at)`. Nessun touch anonimo.
iPhone (senza claim PC) continua a ricevere 403 `not_pc_session`.
