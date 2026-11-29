# APPLIED staging 2026-11-27 — exchange: idle per QR standard
# (era DRAFT; ora in `supabase/functions/device-login-exchange/` su bpnwxkhtyirivspbyabt v5)

Sostituire il blocco che setta idle solo su `school_kiosk` con:

```ts
// Tutte le sessioni PC (standard + kiosk) hanno idle server 15m.
idleExpiresAt = new Date(Date.now() + 15 * 60_000).toISOString();
if (row.session_mode === "school_kiosk") {
  const mins = row.kiosk_ttl_minutes ?? 120;
  pcSessionExpires = new Date(Date.now() + mins * 60_000).toISOString();
} else {
  // Tetto assoluto sessione QR PC (anti-touch infinito). Non è pairing.
  pcSessionExpires = new Date(Date.now() + 12 * 60 * 60_000).toISOString();
}
```

Workstation_id resta opzionale; predicato continua a richiedere postazione
**solo** se `session_mode === 'school_kiosk'`.
