# Accesso app allievo creato dalla scuola (backoffice)

## Due flussi separati

### 1. Registrazione autonoma (app studente)

- Schermata: `StudentRegistrationPage`
- Repository: `studentAuthRepository.register()`
- Il dispositivo esegue `auth.signUp` come **futuro allievo**, poi RPC `register_student_app`, che **inserisce** una nuova riga in `public.students` e una in `public.school_user_roles` con `role = 'student'`.

Questo flusso **non** usa l’Edge Function descritta sotto e resta l’unico percorso “mi iscrivo da solo”.

### 2. Nuova pratica + accesso app (segreteria)

- **Anagrafica**: `createBackofficeStudent` (client backoffice) — nessun `signUp`, nessuna modifica sessione admin.
- **Credenziali app**: solo tramite **`create-student-app-access`** (Edge Function), che usa **Admin API** con **service role** lato server (mai nel client Flutter).

**Divieti**

- Non usare `auth.signUp` dal client Flutter **admin** per creare l’account allievo (rischio cambio sessione e violazione modello staff-safe).
- Non embedding della **service role** nell’app Flutter: resta solo nell’ambiente della Edge Function.
- **Password temporanea**: non viene mai salvata in `public.students` né in altre tabelle; è restituita **solo** nel JSON di risposta HTTP della function.

### Sincronizzazione email anagrafica (PATCH 5B1-bis)

L’RPC `link_student_app_access` accetta un terzo argomento opzionale **`p_email`**:

- Se `p_email` è valorizzato (dopo `btrim`), viene normalizzato in **minuscolo** e scritto in **`public.students.email`**, allineando l’anagrafica all’email usata per l’account Supabase Auth creato dalla function.
- Se `p_email` è `NULL` o stringa vuota, la colonna **`students.email` non viene modificata** (comportamento idempotente / chiamate dirette service_role senza aggiornamento email).

La Edge Function **normalizza** l’email nel body (`trim`, `lowercase`, controlli minimi: `@`, dominio con `.`) e passa sempre **`p_email`** uguale all’email usata per `admin.createUser`, così Auth e anagrafica restano coerenti.

## Componenti tecnici

| Componente | Ruolo |
|------------|--------|
| `public.link_student_app_access(p_student_id, p_user_id, p_email)` | RPC `SECURITY DEFINER`: aggiorna `students.user_id`, opz. `students.email`, `auth_user_id` se colonna esiste; inserisce/valida `school_user_roles` con `role = 'student'`. **Eseguibile solo da `service_role`**. |
| `supabase/functions/create-student-app-access` | Verifica JWT staff (`school_user_roles`). `action=precheck` classifica email **senza** write Auth e **senza** `generateLink` (niente side-effect su `recovery_sent_at`). Create: default `email_invite` → `inviteUserByEmail`; alternativa `temporary_password` → `createUser` + password **solo in HTTP**. 409 tipizzati (`EMAIL_LINKED_STUDENT`, `EMAIL_SELF_REGISTERED`, `EMAIL_AUTH_UNLINKED`, …) con `emailSent:false`. **Nessun auto-link** Auth esistente. |
| `supabase/functions/student-auth-email` | Staff: `resend_activation` / `send_recovery` via GoTrue (`/resend`, `/recover`). Rate limit 60s. Non dichiara inviato se il provider fallisce. |

## GATE K.12B.12 — Email già registrata

### Precheck preventivo (staff)

Il client Flutter chiama `action=precheck` **prima** di creare una nuova anagrafica con «Crea accesso app», e di nuovo lato server al create (TOCTOU).

Codici principali:

| Codice | Significato | UX |
|--------|-------------|-----|
| `EMAIL_LINKED_STUDENT` | Auth/anagrafica già collegati | Apri anagrafica esistente; nessuna email inviata |
| `EMAIL_SELF_REGISTERED` | Privatista già in app | Apri anagrafica; nessuna email inviata |
| `EMAIL_AUTH_UNLINKED` | Auth orfano | Stop; **niente** auto-link |
| `EMAIL_ORPHAN_ANAGRAFICA` | Anagrafica con stessa email e `user_id` null | Apri quella scheda; evita duplicato |
| `EMAIL_STAFF_CONFLICT` | Email di personale scuola | Cambia indirizzo |

### Procedura recupero anagrafica di prova con `user_id` NULL

Niente cancellazioni automatiche. Operazione manuale del titolare / ops:

1. Individuare la riga `students` orfana (email nota, `user_id` null) e l’eventuale Auth esistente (stessa email).
2. Se l’Auth è **già collegato** ad altra anagrafica: **non** collegare di nuovo; usare/aprire l’anagrafica corretta; l’orfana resta come pratica/test da gestire a mano (flag TEST / archiviazione umana).
3. Se l’Auth è **non collegato** e si vuole associare all’orfana: solo dopo verifica esplicita, chiamare `link_student_app_access` con service_role (fuori dalla UI create). Non ripetere invite se l’utente Auth esiste già.
4. Se serve solo collaudo invite: usare un’email **nuova**, non riusata.
5. Non cancellare utenti Auth né anagrafiche reali; non toccare SMTP/DNS/template per questo caso.

## Configurazione e deploy (manuale)

1. Applicare la migration SQL sul progetto Supabase (es. `supabase db push` o SQL Editor) quando pronti — **non** è incluso deploy automatico in questa patch.
2. Deploy function:  
   `supabase functions deploy create-student-app-access`  
   Valutare `--no-verify-jwt` se la function valida lei il Bearer (come in questo template).
3. Variabili: su hosting Supabase, `SUPABASE_SERVICE_ROLE_KEY` e `SUPABASE_URL` sono tipicamente già disponibili; la function usa anche `SUPABASE_ANON_KEY` per risolvere il chiamante con lo stesso JWT del client.
4. Redirect password_setup (Edge `create-student-app-access` + `student-auth-email`): secret **`LIANA_AUTH_REDIRECT_HOST`**
   - staging: `app-rc.autoscuolaliana.it`
   - produzione: `nautica.autoscuolaliana.it`
   Fallback automatico dal project ref in `SUPABASE_URL`. Il client non può forzare host arbitrari: l’URL finale è sempre `https://<host>/?liana_auth=password_setup`.

## Collegamento Flutter (futuro)

- Non usare `functions.invoke` dal client finché non definita UX/policy (es. checkbox “Crea accesso app”, invio email obbligatoria).
- Il client invierà `Authorization: Bearer <JWT staff>` + JSON `{ studentId, email, password? }`.
