-- =============================================================================
-- GATE K.12B.13 — UNIQUE email anagrafica (case-insensitive)
--
-- Blocca anagrafiche duplicate per email su create/update segreteria e RPC
-- self-reg. Staging verificato senza duplicati prima del deploy.
-- Non tocca Auth, Extra, payments, registro pratiche.
-- =============================================================================

CREATE UNIQUE INDEX IF NOT EXISTS students_email_lower_uq
  ON public.students (lower(btrim(email)))
  WHERE email IS NOT NULL AND btrim(email) <> '';

COMMENT ON INDEX public.students_email_lower_uq IS
  'K.12B.13: una sola anagrafica per email (lower+trim). Staff/UX tipizzano 23505.';
