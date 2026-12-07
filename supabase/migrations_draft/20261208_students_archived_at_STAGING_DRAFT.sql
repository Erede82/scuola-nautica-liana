-- DRAFT STAGING ONLY — Gate J.1
-- Soft-archive allievi SENZA riusare is_test_account.
-- NON applicare in produzione senza gate dedicato.
--
-- Obiettivi:
-- 1) Campo dedicato reversibile: students.archived_at
-- 2) RPC admin set/clear archive + audit
-- 3) Nessun DELETE Auth/quiz/ledger/dossier
-- 4) Non tocca registration_status di default (opzionale lato app)

BEGIN;

ALTER TABLE public.students
  ADD COLUMN IF NOT EXISTS archived_at timestamptz NULL;

COMMENT ON COLUMN public.students.archived_at IS
  'Soft-archive gestionale. NULL = attivo in elenchi. Valorizzato = archiviato (storico preservato). Indipendente da is_test_account.';

CREATE INDEX IF NOT EXISTS students_archived_at_idx
  ON public.students (archived_at)
  WHERE archived_at IS NOT NULL;

-- RPC: solo school_admin (allineare a set_student_test_account_flag)
CREATE OR REPLACE FUNCTION public.set_student_archived(
  p_student_id uuid,
  p_archived boolean,
  p_reason text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_old timestamptz;
  v_new timestamptz;
BEGIN
  IF p_student_id IS NULL OR p_archived IS NULL THEN
    RAISE EXCEPTION 'set_student_archived_invalid_args';
  END IF;

  -- TODO staging: assert_school_admin() o equivalente già collaudato

  SELECT s.archived_at INTO v_old
  FROM public.students s
  WHERE s.id = p_student_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'student_not_found';
  END IF;

  v_new := CASE WHEN p_archived THEN coalesce(v_old, now()) ELSE NULL END;

  UPDATE public.students
  SET archived_at = v_new
  WHERE id = p_student_id;

  INSERT INTO public.backoffice_activity_events (
    student_id, event_type, title, description, occurred_at, actor_display_name
  ) VALUES (
    p_student_id,
    'onboardingStatusChanged',
    CASE WHEN p_archived THEN 'Allievo archiviato' ELSE 'Allievo ripristinato da archivio' END,
    coalesce(nullif(trim(p_reason), ''), 'set_student_archived'),
    now(),
    'set_student_archived'
  );

  RETURN jsonb_build_object(
    'student_id', p_student_id,
    'archived', p_archived,
    'archived_at', v_new,
    'old_archived_at', v_old
  );
END;
$$;

REVOKE ALL ON FUNCTION public.set_student_archived(uuid, boolean, text) FROM PUBLIC;
-- GRANT EXECUTE … TO authenticated; + RLS/admin checks in apply staging

COMMIT;

-- Note operative (non SQL):
-- * Elenco FE: filtro Attivi (archived_at IS NULL) / Archiviati / Tutti — separato da Ordinari/Test/Tutti.
-- * Accesso QR: archiviato ⇒ trattare come non operativo (gate UI + eventuale deny Edge in gate successivo).
-- * Sessioni PC: revoca best-effort in gate dedicato (Edge staff), non in questa migration.
-- * Multischeda A12: applicare SOLO dopo gate titolare; ledger 2026/00001 intatto.
