# Collaudo reale PC scuola — istruzioni (staging app-rc)

Build live: `2026.11.27.6` / `LIANA-SCHOOL-PC-COLLAUDO-PREP` su `app-rc.autoscuolaliana.it` (Basic Auth).
Backend: Supabase staging `bpnwxkhtyirivspbyabt`.

## Kill switch
Vedi `DEVICE_LOGIN_SCHOOL_PC_COLLAUDO_KILL_SWITCH.md`.

## Procedura manuale (non ancora PASS)

1. Accedi come school_admin su app-rc.
2. Drawer → **Computer della scuola**.
3. Aggiungi postazione tecnica (`COLLAUDO-TECH-1`).
4. Annota codice monouso (una volta).
5. Browser PC: Accedi con QR → Associa computer → codice.
6. Ricarica QR: label «Computer della scuola».
7. Studente tecnico: Collega computer → conferma → Home PC.
8. **Termina sessione** (revoca server + ritorno QR).
9. Idle 13/15, iPhone indipendente, JWT dopo revoca.
10. Admin → **Revoca** postazione; senza proof create kiosk resta 403.
