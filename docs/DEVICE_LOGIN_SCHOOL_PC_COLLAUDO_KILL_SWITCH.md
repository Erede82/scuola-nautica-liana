# Kill switch collaudo PC scuola

Ordine rapido (staging):

1. **Build**: ridistribuire senza `--dart-define=SCHOOL_PC_COLLAUDO=true` (default OFF).
2. **Server**: Admin → Computer della scuola → **Revoca** sulla postazione di prova.
3. **Edge** (emergenza): disabilitare `school-workstation-admin` / `device-login-touch` su staging (QR standard resta).

Produzione: il gate rifiuta `pklzvgpflvvuucdpzsga` anche se il define fosse presente per errore.
