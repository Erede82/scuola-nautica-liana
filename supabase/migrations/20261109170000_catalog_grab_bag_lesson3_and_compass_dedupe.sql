-- =============================================================================
-- P0 catalogo: Grab Bag → lezione 3 + esclusione gemella compasso dal banco
-- =============================================================================
-- Locale. NON applicare in produzione senza autorizzazione del titolare.
-- Non altera migrazioni già applicate in lab (…153000, …160000).
--
-- Canonico compasso (maggior uso storico): 9a6a5a70-e9ce-4324-9dd7-f5f2abcc4be9
-- Escluso dal nuovo allenamento:        6b2f8990-d6cb-406f-a75c-3b087348c67c
-- Entrambi restano in questions e nello storico.

-- 1) Grab Bag → lezione 3 (solo quell'UUID, solo se ancora non classificata).
UPDATE public.questions
SET lesson_number = 3
WHERE id = 'd967948c-ea06-49a8-8d2b-ca37446e6c2a'
  AND license_category = 'A12'
  AND exam_topic_code = 'SICUREZZA'
  AND (lesson_number IS NULL OR lesson_number <= 0);

-- Idempotenza: se già a 3, nessuna riga aggiornata; se altro valore inatteso, non toccare.
-- (Il WHERE sopra non sovrascrive una lezione già positiva diversa.)

CREATE TABLE IF NOT EXISTS public.practice_question_bank_exclusions (
  question_id uuid PRIMARY KEY
    REFERENCES public.questions (id) ON DELETE RESTRICT,
  canonical_question_id uuid
    REFERENCES public.questions (id) ON DELETE RESTRICT,
  reason text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT practice_bank_exclusion_not_self
    CHECK (canonical_question_id IS NULL OR canonical_question_id <> question_id)
);

ALTER TABLE public.practice_question_bank_exclusions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS practice_bank_exclusions_read ON public.practice_question_bank_exclusions;
CREATE POLICY practice_bank_exclusions_read
  ON public.practice_question_bank_exclusions
  FOR SELECT
  TO authenticated
  USING (true);

REVOKE ALL ON TABLE public.practice_question_bank_exclusions FROM PUBLIC;
GRANT SELECT ON TABLE public.practice_question_bank_exclusions TO authenticated;
REVOKE INSERT, UPDATE, DELETE ON TABLE public.practice_question_bank_exclusions FROM authenticated;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    REVOKE ALL ON TABLE public.practice_question_bank_exclusions FROM anon;
  END IF;
END
$$;

INSERT INTO public.practice_question_bank_exclusions (
  question_id, canonical_question_id, reason
) VALUES (
  '6b2f8990-d6cb-406f-a75c-3b087348c67c',
  '9a6a5a70-e9ce-4324-9dd7-f5f2abcc4be9',
  'A12 L12 gemella identica (compasso): esclusa dal banco progressivo; ID storico conservato'
)
ON CONFLICT (question_id) DO NOTHING;

-- Banco ciclo = domande classificate meno esclusioni (coerente con Lezioni/Multischeda).
CREATE OR REPLACE FUNCTION public.request_new_practice_cycle(
  p_license_category text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_cycle uuid;
  v_missing integer;
  v_total integer;
  v_status text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'authentication required';
  END IF;
  IF p_license_category NOT IN ('A12', 'D1') THEN
    RAISE EXCEPTION 'unsupported license category';
  END IF;

  PERFORM public.fetch_practice_cycle_state(p_license_category);
  SELECT id INTO v_cycle
  FROM public.practice_cycles
  WHERE student_id = v_uid
    AND license_category = p_license_category
    AND closed_at IS NULL
  FOR UPDATE;

  SELECT count(*) INTO v_total
  FROM public.questions q
  WHERE q.license_category = p_license_category
    AND q.lesson_number IS NOT NULL
    AND q.lesson_number > 0
    AND NOT EXISTS (
      SELECT 1
      FROM public.practice_question_bank_exclusions e
      WHERE e.question_id = q.id
    );

  SELECT count(*) INTO v_missing
  FROM public.questions q
  WHERE q.license_category = p_license_category
    AND q.lesson_number IS NOT NULL
    AND q.lesson_number > 0
    AND NOT EXISTS (
      SELECT 1
      FROM public.practice_question_bank_exclusions e
      WHERE e.question_id = q.id
    )
    AND NOT EXISTS (
      SELECT 1 FROM public.practice_question_progress p
      WHERE p.cycle_id = v_cycle
        AND p.question_id = q.id
    );

  IF v_total = 0 OR v_missing > 0 THEN
    RETURN jsonb_build_object('ok', false, 'status', 'incomplete');
  END IF;

  SELECT r.status INTO v_status
  FROM public.practice_cycle_requests r
  WHERE r.student_id = v_uid
    AND r.license_category = p_license_category
    AND r.cycle_id = v_cycle
  FOR UPDATE;

  IF v_status = 'pending' THEN
    RETURN jsonb_build_object('ok', true, 'status', 'pending', 'created', false);
  END IF;

  IF v_status = 'rejected' THEN
    UPDATE public.practice_cycle_requests
    SET status = 'pending',
        requested_at = now()
    WHERE student_id = v_uid
      AND license_category = p_license_category
      AND cycle_id = v_cycle;
    RETURN jsonb_build_object('ok', true, 'status', 'pending', 'created', true);
  END IF;

  IF v_status = 'approved' THEN
    RETURN jsonb_build_object('ok', false, 'status', 'approved');
  END IF;

  INSERT INTO public.practice_cycle_requests (
    student_id, license_category, cycle_id, status
  ) VALUES (
    v_uid, p_license_category, v_cycle, 'pending'
  );
  RETURN jsonb_build_object('ok', true, 'status', 'pending', 'created', true);
END;
$$;
