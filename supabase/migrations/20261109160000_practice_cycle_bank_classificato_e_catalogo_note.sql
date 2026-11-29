-- =============================================================================
-- P0 didattica: banco ciclo = solo domande classificate + note catalogo
-- =============================================================================
-- Locale / lab. NON applicare in produzione senza autorizzazione del titolare.
-- Non modifica 20261105160000 già applicata in prod.
--
-- Contesto catalogo (lab verificato 2026-11-09):
--
-- 1) Domanda A12 senza lesson_number
--    id: d967948c-ea06-49a8-8d2b-ca37446e6c2a
--    prompt: Il "Grab Bag" deve:
--    exam_topic_code / source: SICUREZZA / SICUREZZA DELLA NAVIGAZIONE
--    Non è in quiz_set_items; Lezioni/Multischeda progressive non la propongono
--    (pool da lesson_number). La sorella "Il Grab Bag è:" è in lezione 3, ma
--    SICUREZZA compare anche in lezioni 4/5/14 → NESSUNA assegnazione automatica.
--    Correzione lesson_number=3 SOLO con decisione esplicita del titolare.
--
-- 2) request_new_practice_cycle contava TUTTE le questions della categoria,
--    quindi la domanda non classificata rendeva incomplete il ciclo per sempre.
--    Allineamento: banco esercitabile = license_category + lesson_number > 0.
--
-- 3) Duplicati testo+opzioni: 7/8 coppie sono varianti con figure e correct
--    diverse (da conservare). 1 sola gemella A12 identica (compasso, L12) —
--    deduplica UI solo dopo decisione titolare (preserva ID storici).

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

  -- Solo domande del percorso lezioni/multischede (classificate).
  SELECT count(*) INTO v_total
  FROM public.questions q
  WHERE q.license_category = p_license_category
    AND q.lesson_number IS NOT NULL
    AND q.lesson_number > 0;

  SELECT count(*) INTO v_missing
  FROM public.questions q
  WHERE q.license_category = p_license_category
    AND q.lesson_number IS NOT NULL
    AND q.lesson_number > 0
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

-- Opzionale (NON eseguito): assegnazione lezione dopo OK titolare.
-- UPDATE public.questions
-- SET lesson_number = 3
-- WHERE id = 'd967948c-ea06-49a8-8d2b-ca37446e6c2a'
--   AND license_category = 'A12'
--   AND lesson_number IS NULL;
