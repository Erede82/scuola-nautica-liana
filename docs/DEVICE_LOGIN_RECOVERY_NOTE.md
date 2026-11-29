# QR Login — recupero nel workspace registri (2026-11-27)

Sorgente: `scuola_nautica_liana_integrazione_post_live` (HEAD `403f3ad` + dirty QR).
Target: workspace principale (HEAD `cc848a1` + fix registri/`enrollment_date`).

## Isolamento

- Copiati solo artefatti QR (services/widgets/pages/tests/Edge/migration draft/script/docs).
- Non importato il worktree intero: login/auth/Instant/registri recenti restano quelli del workspace principale.
- UI PC: shell premium esistente + `DeviceLoginPcQrPanel` (niente sovrascrittura grezza della pagina).
- Account: tile «Collega un computer» → `CollegaComputerPage`.
- Modalità «Computer della scuola» / `school_kiosk`: **disabilitata** in UI (sempre `false`) finché la revoca non invalida le risorse server-side oltre al logout client.

## Non fatto in questa fase

- Nessuna migrazione DB QR applicata.
- Nessun deploy Edge / secret / PWA.
- Nessuna modifica produzione.
