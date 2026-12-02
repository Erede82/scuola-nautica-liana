# Checklist release — Scuola Nautica Liana (app)

Ogni candidate release deve accompagnare questa checklist.  
**Produzione:** solo dopo GO esplicito del titolare.

Pipeline completa (SVILUPPO → STAGING → FREEZE → PROD) e checklist ampliata:
vedi [`RELEASE_PIPELINE.md`](./RELEASE_PIPELINE.md).

## Identità build

- [ ] `APP_VERSION` (es. `2026.11.28.7`)
- [ ] `marker` univoco
- [ ] `commit` git identificabile (working tree pulito o commit dedicato)
- [ ] `backend` = staging | production
- [ ] `supabase_project_ref` coerente
- [ ] ZIP + `.sha256` in `build/deploy/`

## Gate automatico

```bash
ALLOW_STAGING_WITHOUT_QR_E2E=1 \
  bash scripts/release_gate_staging.sh
# con artefatto:
ALLOW_STAGING_WITHOUT_QR_E2E=1 RELEASE_ZIP=build/deploy/….zip \
  bash scripts/release_gate_staging.sh
```

Blocca se: analyze errori, test critici FAIL, `viewport-fit=cover`, regressioni nav/QR race/perf chrome, SHA mismatch, ZIP production.

## Collaudo manuale obbligatorio (dispositivi)

- [ ] iPhone 375/390/430: drawer proporzionato, logo intero, titoli leggibili
- [ ] nessuno scroll/trascinamento anomalo; scroll verticale contenuti OK
- [ ] QR E2E: **iPhone scansiona → conferma → Mac entra in Home studente**
- [ ] stesso ambiente Supabase su Mac e iPhone
- [ ] account **studente active** (non staff; non `completed` senza Edge allineato)
- [ ] idle 8/10 e revoca JWT OK su Mac
- [ ] sessione iPhone indipendente

Finché QR E2E non è confermato dal titolare: stato **COLLAUDO MANUALE PENDENTE** — **no produzione**.

## Anti-regressioni da non rompere

- niente `viewport-fit=cover` in `web/index.html`
- Admin `SafeArea(top: false)` + `toolbarHeight: 60`
- `SchoolPcSessionChrome` senza `ListenableBuilder`
- throttle `noteActivity` nel PC session guard
- PopScope root Admin/Home
- voce QR assente dal drawer admin
- placeholder Pagamenti online assenti
