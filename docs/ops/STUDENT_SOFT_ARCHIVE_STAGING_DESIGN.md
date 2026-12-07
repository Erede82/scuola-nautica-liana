# Soft-archive allievi (staging design — Gate J.1)

## Problema
- `is_test_account` non può essere l’archivio: Rossi deve restare TEST e operativo.
- Multischeda A12 va esclusa dagli elenchi senza cancellare ledger `2026/00001`, quiz, Auth, audit.

## Campo dedicato
`students.archived_at timestamptz NULL` (draft: `supabase/migrations_draft/20261208_students_archived_at_STAGING_DRAFT.sql`)

| Stato | Significato |
|-------|-------------|
| `archived_at IS NULL` | Attivo in elenchi (soggetto a Ordinari/Test/Tutti) |
| `archived_at NOT NULL` | Archiviato; storico preservato; ripristino = `NULL` |

## Flusso FE (dopo apply staging)
1. Filtro elenco: **Attivi** (default) / **Archiviati** / **Tutti gli stati archivio**.
2. Indipendente da Ordinari/Test/Tutti.
3. Scheda 360: azione «Archivia» / «Ripristina» via RPC `set_student_archived`.

## Accesso e sessioni (gate successivo)
- QR: allievo archiviato non operativo (UI + eventuale Edge).
- Revoca sessioni PC / ban Auth: gate separato, non automatico in questa migration.

## Multischeda
Nessuna applicazione automatica. Solo dopo gate titolare su staging/prod.

## Vietato
DELETE Auth/students/quiz/ledger; void `2026/00001`; riuso di `is_test_account` come archivio.
