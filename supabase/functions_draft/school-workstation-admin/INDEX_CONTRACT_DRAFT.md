# `school-workstation-admin` — contratto (codice in `supabase/functions/`)

**NON DEPLOYATO.** school_kiosk OFF.

## Ruoli

| Azione | Chi | Auth |
|---|---|---|
| `list` `create` `grant` `revoke` `status` | staff (`school_admin`\|`admin`\|`staff`) | Bearer JWT |
| `claim` | browser PC | anon + rate-limit IP |

## Sicurezza

- Tabelle solo service_role (REVOKE client).
- Codice monouso: hash `sha256(pepper:wscode:CODE)`, TTL 15m, `consumed_at` atomico.
- Proof: hash `sha256(pepper:ws:PROOF)` → `school_workstation_sessions` (allineato a device-login-create).
- Revoke: soft `school_workstations` + `school_workstation_sessions` + `device_login_pc_sessions` + best-effort DELETE GoTrue session.
- Audit: `device_login_audit_events`.
- Flag Flutter non autorizza nulla.
