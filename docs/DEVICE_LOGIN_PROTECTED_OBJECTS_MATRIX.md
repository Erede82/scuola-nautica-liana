# Matrice oggetti protetti — QR PC condivisi (DRAFT locale)

`school_kiosk` OFF. Nessuna modifica remota applicata.

Classificazione accesso dopo wiring (previsto):

| Oggetto | Tipo | Oggi (JWT studente) | Dopo predicato AND | Note |
|---|---|---|---|---|
| `students` SELECT own | RLS | `is_own_student` | + `device_login_access_allowed` | |
| `profiles` CRUD own | RLS | own uid | + predicato | |
| unlock/exam/guidance/extra/orders | RLS | own | + predicato | |
| practice_* read | RLS | own | + predicato | |
| multi_topic / exam_quiz attempts | RLS | own | + predicato | |
| assigned_quizzes* | RLS | own | + predicato | |
| `submit_*_quiz_attempt` | RPC DEFINER | uid | + `device_login_require_access` | bypassa RLS tabella |
| practice RPC record_* | RPC DEFINER | uid | + require | |
| assigned quiz RPC | RPC DEFINER | uid | + require | |
| `quiz_results` / `quiz_attempt_answers` | INSERT/SELECT diretto | draft `20261127c` SELECT+INSERT + predicato; no UPDATE/DELETE | PostgREST chiuso in draft | RPC DEFINER studente: `20261127d` (fetch) + `20261127e` (14 RPC); staff/helper fuori |
| `student-documents` / `student-photos` | Storage | staff only | N/A studente | |
| `quiz-images` | Storage | catalogo | no PII | |
| Realtime studente | — | assente | N/A | |
| `create-stripe-checkout-session` | Edge | getUser | check PC session | |
| `device-login-*` | Edge | service | invariato path standard | kiosk richiede proof |

## Casi deny/allow (futuri test API staging)

| # | Caso | Atteso |
|---|---|---|
| 1 | PC autorizzato, JWT con `liana_pc` + riga attiva | ALLOW (own data) |
| 2 | Stesso PC dopo revoke (`revoked_at`) | DENY |
| 3 | Vecchio access JWT post-revoke | DENY |
| 4 | Refresh dopo hard revoke GoTrue | DENY refresh |
| 5 | `expires_at` / `idle_expires_at` passato | DENY |
| 6 | Postazione revocata | DENY |
| 7 | Claim `liana_pc` senza riga / mismatch | DENY |
| 8 | iPhone senza claim/riga | ALLOW invariato |
| 9 | Secondo PC stesso studente | indipendente; revoke uno ≠ altro |
| 10–12 | Quiz write / RPC / storage PII | DENY post-revoke |
| 13 | Edge privilegiate | no escalate; checkout check |
| 14–16 | multi-tab / quiz in corso / reopen | UI logout + API DENY |
