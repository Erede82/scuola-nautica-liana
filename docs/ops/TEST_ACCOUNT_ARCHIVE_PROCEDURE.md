# Procedura amministrativa — archiviazione/eliminazione account di collaudo

**Stato:** preparata, NON eseguita.
**Ambiente produzione:** non applicare senza autorizzazione distinta del titolare.

## Account candidati (produzione, sola lettura)

| Account | students.id | Auth | Registro | Note |
|---|---|---|---|---|
| Rossi Vin (`dubmini@libero.it`) | `1b64f673-…` | `9c82cb6b-…` | 2026/00008 | Eventi staff minimi; no pagamenti |
| Test Multischeda A12 (`test12@prova.it`) | `818961a8-…` | `ecf3b68e-…` | 2026/00001 | Quiz/unlock intensi; ordine online `pending_payment` 99€ **da conservare** |

## Prima di qualsiasi azione

1. Marcare `is_test_account=true` (RPC admin).
2. Classificare dossier come `collaudo` (RPC admin).
3. Backup mirato JSON di students, practice_dossiers, ledger, audit, quiz, unlocks, orders.
4. Decidere se **archiviare** (flag + esclusione report) o **eliminare** anagrafica.

## Dati da conservare sempre

- `practice_registry_rectification_audit` (append-only)
- Numeri annullati nel ledger (`voided`) — non riuso automatico
- Ordini online / Stripe / pagamenti / contabilità (anche `pending_payment`)
- Eventuali documenti con obblighi di conservazione

## Dati tipicamente eliminabili (solo collaudo, dopo backup)

- Progressi quiz / cicli / unlock Studio dell’account TEST
- Sessioni Auth
- Scheda `students` + dossier (dopo `void_practice_registry_number`)
- Ruoli `school_user_roles` studente

## Ordine controllato (no CASCADE indiscriminati)

1. `void_practice_registry_number` (motivo obbligatorio) → numero in ledger `voided`
2. Eliminare dipendenze quiz/unlock esplicite per student_id / auth uid
3. DELETE `practice_dossiers` (dopo void)
4. DELETE `students`
5. Admin API delete Auth user
6. Verificare assenza orfani; progressivo successivo = max(dossier+ledger)+1

## Non fare

- Cancellazione massiva
- Riuso automatico dei numeri voided
- Modifica catalogo Quiz / Comandante / QR Login
- Deploy o push senza autorizzazione
