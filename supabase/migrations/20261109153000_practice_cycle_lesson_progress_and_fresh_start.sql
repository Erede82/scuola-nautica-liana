
-- =============================================================================
-- P0 didattica: completamenti lezione → practice_question_progress + fresh start
-- =============================================================================
-- Non modifica la migration già applicata 20261105160000.
-- Idempotente: CREATE OR REPLACE / GRANT IF / ALTER IF.
-- NON applicare in produzione senza autorizzazione esplicita del titolare.

-- Import lezione: submission_id può essere il quiz_result_id (tracciabile) oppure
-- NULL se lo storico non ha submission client; la colonna base era NOT NULL.
ALTER TABLE public.practice_question_progress
  ALTER COLUMN submission_id DROP NOT NULL;

CREATE OR REPLACE FUNCTION public.fetch_practice_cycle_state(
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
  v_opened timestamptz;
  v_synced timestamptz;
  v_previous uuid;
  v_reconciled timestamptz;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'authentication required';
  END IF;
  IF p_license_category NOT IN ('A12', 'D1') THEN
    RAISE EXCEPTION 'unsupported license category';
  END IF;

  SELECT id, opened_at, lesson_review_synced_at, previous_cycle_id, reconciled_at
    INTO v_cycle, v_opened, v_synced, v_previous, v_reconciled
  FROM public.practice_cycles
  WHERE student_id = v_uid
    AND license_category = p_license_category
    AND closed_at IS NULL
  FOR UPDATE;

  IF v_cycle IS NULL THEN
    BEGIN
      INSERT INTO public.practice_cycles (student_id, license_category, opened_by)
      VALUES (v_uid, p_license_category, v_uid)
      RETURNING id, opened_at INTO v_cycle, v_opened;
      v_previous := NULL;
      v_reconciled := NULL;
    EXCEPTION
      WHEN unique_violation THEN
        -- Due aperture simultanee: resta il ciclo già creato, senza errore.
        SELECT id, opened_at, lesson_review_synced_at, previous_cycle_id, reconciled_at
          INTO v_cycle, v_opened, v_synced, v_previous, v_reconciled
        FROM public.practice_cycles
        WHERE student_id = v_uid
          AND license_category = p_license_category
          AND closed_at IS NULL;
        IF v_cycle IS NULL THEN
          RAISE;
        END IF;
    END;
  END IF;

  -- Storico multischeda dimostrabile: solo il primo ciclo, solo risposte con opzione.
  IF v_previous IS NULL AND v_reconciled IS NULL THEN
    INSERT INTO public.practice_question_progress (
      cycle_id, question_id, topic, completed_at, submission_id
    )
    SELECT v_cycle,
           a.question_id,
           min(a.lesson_number_snapshot),
           min(t.completed_at),
           (min(t.client_submission_id::text))::uuid
    FROM public.multi_topic_quiz_attempt_answers a
    JOIN public.multi_topic_quiz_attempts t ON t.id = a.attempt_id
    WHERE t.user_id = v_uid
      AND t.license_category = p_license_category
      AND t.completed_at < v_opened
      AND a.selected_option IS NOT NULL
      AND btrim(a.selected_option) <> ''
    GROUP BY a.question_id
    ON CONFLICT DO NOTHING;

    INSERT INTO public.practice_review_items (
      cycle_id, question_id, student_id, topic, wrong_count,
      last_wrong_at, status, recovered_at, source
    )
    SELECT v_cycle,
           wrongs.question_id,
           v_uid,
           wrongs.topic,
           wrongs.wrong_count,
           wrongs.last_wrong_at,
           CASE WHEN latest.is_correct THEN 'recovered' ELSE 'active' END,
           CASE WHEN latest.is_correct THEN latest.at ELSE NULL END,
           'multischeda'
    FROM (
      SELECT a.question_id,
             min(a.lesson_number_snapshot) AS topic,
             count(*) AS wrong_count,
             max(t.completed_at) AS last_wrong_at
      FROM public.multi_topic_quiz_attempt_answers a
      JOIN public.multi_topic_quiz_attempts t ON t.id = a.attempt_id
      WHERE t.user_id = v_uid
        AND t.license_category = p_license_category
        AND t.completed_at < v_opened
        AND a.selected_option IS NOT NULL
        AND btrim(a.selected_option) <> ''
        AND a.is_correct = false
      GROUP BY a.question_id
    ) wrongs
    JOIN (
      SELECT DISTINCT ON (a.question_id)
             a.question_id,
             a.is_correct,
             t.completed_at AS at
      FROM public.multi_topic_quiz_attempt_answers a
      JOIN public.multi_topic_quiz_attempts t ON t.id = a.attempt_id
      WHERE t.user_id = v_uid
        AND t.license_category = p_license_category
        AND t.completed_at < v_opened
        AND a.selected_option IS NOT NULL
        AND btrim(a.selected_option) <> ''
      ORDER BY a.question_id, t.completed_at DESC
    ) latest ON latest.question_id = wrongs.question_id
    ON CONFLICT DO NOTHING;

    UPDATE public.practice_cycles
    SET reconciled_at = now()
    WHERE id = v_cycle;
  END IF;

  -- Schede lezione: solo eventi successivi al watermark, identificati da
  -- quiz_result_id + question_id. Un evento già importato non incrementa di nuovo.
  WITH candidate AS (
    SELECT a.quiz_result_id,
           a.question_id,
           COALESCE(q.lesson_number, s.lesson_number, 0) AS topic,
           COALESCE(a.answered_at, r.completed_at) AS at,
           a.is_correct,
           ('lesson:' || a.quiz_result_id::text || ':' || a.question_id::text) AS event_key
    FROM public.quiz_attempt_answers a
    JOIN public.quiz_results r
      ON r.id = a.quiz_result_id AND r.user_id = v_uid
    JOIN public.quiz_sets s ON s.id = r.quiz_set_id
    JOIN public.questions q ON q.id = a.question_id
    WHERE a.user_id = v_uid
      AND s.kind = 'lesson'
      AND s.license_category = p_license_category
      AND a.selected_option IS NOT NULL
      AND btrim(a.selected_option::text) <> ''
      AND (
        COALESCE(a.answered_at, r.completed_at) >
          COALESCE(v_synced, '-infinity'::timestamptz)
        OR (
          v_synced IS NOT NULL
          AND COALESCE(a.answered_at, r.completed_at) = v_synced
          AND NOT EXISTS (
            SELECT 1
            FROM public.practice_imported_events e
            WHERE e.cycle_id = v_cycle
              AND e.event_key =
                ('lesson:' || a.quiz_result_id::text || ':' || a.question_id::text)
          )
        )
      )
  ),
  fresh AS (
    INSERT INTO public.practice_imported_events (cycle_id, event_key)
    SELECT v_cycle, c.event_key
    FROM candidate c
    ON CONFLICT DO NOTHING
    RETURNING event_key
  ),
  applied AS (
    SELECT c.*
    FROM candidate c
    JOIN fresh f ON f.event_key = c.event_key
  ),
  -- Completamenti lezione: ogni risposta registrata entra una sola volta (idempotente via fresh).
  progressed AS (
    INSERT INTO public.practice_question_progress (
      cycle_id, question_id, topic, completed_at, submission_id
    )
    SELECT v_cycle,
           a.question_id,
           (array_agg(a.topic ORDER BY a.at DESC, a.quiz_result_id DESC))[1],
           max(a.at),
           (array_agg(a.quiz_result_id ORDER BY a.at DESC, a.quiz_result_id DESC))[1]
    FROM applied a
    GROUP BY a.question_id
    ON CONFLICT DO NOTHING
    RETURNING question_id
  ),
  per_question AS (
    SELECT question_id,
           (array_agg(topic ORDER BY at DESC, quiz_result_id DESC))[1] AS topic,
           (count(*) FILTER (WHERE is_correct = false))::integer AS new_wrongs,
           max(at) FILTER (WHERE is_correct = false) AS last_wrong_at,
           (array_agg(is_correct ORDER BY at DESC, quiz_result_id DESC))[1]
             AS latest_correct,
           (array_agg(at ORDER BY at DESC, quiz_result_id DESC))[1] AS latest_at
    FROM applied
    GROUP BY question_id
  ),
  upserted AS (
    INSERT INTO public.practice_review_items (
      cycle_id, question_id, student_id, topic, wrong_count,
      last_wrong_at, status, recovered_at, source
    )
    SELECT v_cycle,
           p.question_id,
           v_uid,
           p.topic,
           p.new_wrongs,
           p.last_wrong_at,
           CASE WHEN p.latest_correct THEN 'recovered' ELSE 'active' END,
           CASE WHEN p.latest_correct THEN p.latest_at ELSE NULL END,
           'lesson'
    FROM per_question p
    WHERE p.new_wrongs > 0
    ON CONFLICT (cycle_id, question_id) DO UPDATE
    SET wrong_count = public.practice_review_items.wrong_count + EXCLUDED.wrong_count,
        last_wrong_at = GREATEST(
          public.practice_review_items.last_wrong_at,
          EXCLUDED.last_wrong_at
        ),
        status = EXCLUDED.status,
        recovered_at = CASE
          WHEN EXCLUDED.status = 'recovered' THEN EXCLUDED.recovered_at
          ELSE public.practice_review_items.recovered_at
        END,
        source = CASE
          WHEN public.practice_review_items.source = 'lesson' THEN 'lesson'
          ELSE 'both'
        END
    RETURNING question_id
  ),
  -- Risposte corrette senza nuovi errori: recuperano eventuali item attivi già presenti.
  recovered AS (
    UPDATE public.practice_review_items i
    SET status = 'recovered',
        recovered_at = p.latest_at
    FROM per_question p
    WHERE i.cycle_id = v_cycle
      AND i.question_id = p.question_id
      AND i.status = 'active'
      AND p.new_wrongs = 0
      AND p.latest_correct IS TRUE
    RETURNING i.question_id
  )
  UPDATE public.practice_cycles c
  SET lesson_review_synced_at = (
    SELECT max(candidate.at) FROM candidate
  )
  WHERE c.id = v_cycle
    AND EXISTS (SELECT 1 FROM fresh)
    AND (
      EXISTS (SELECT 1 FROM upserted)
      OR EXISTS (SELECT 1 FROM progressed)
      OR EXISTS (SELECT 1 FROM recovered)
      OR EXISTS (SELECT 1 FROM per_question WHERE new_wrongs = 0)
    );

  RETURN jsonb_build_object(
    'cycle_id', v_cycle,
    'license_category', p_license_category,
    'completed_question_ids', COALESCE((
      SELECT jsonb_agg(p.question_id)
      FROM public.practice_question_progress p
      WHERE p.cycle_id = v_cycle
    ), '[]'::jsonb),
    'review_items', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'student_id', i.student_id,
        'question_id', i.question_id,
        'topic', i.topic,
        'cycle_id', i.cycle_id,
        'wrong_count', i.wrong_count,
        'last_wrong_at', i.last_wrong_at,
        'status', i.status,
        'recovered_at', i.recovered_at,
        'source', i.source
      ))
      FROM public.practice_review_items i
      WHERE i.cycle_id = v_cycle
    ), '[]'::jsonb),
    'request_status', (
      SELECT r.status
      FROM public.practice_cycle_requests r
      WHERE r.cycle_id = v_cycle
      ORDER BY r.requested_at DESC
      LIMIT 1
    )
  );
END;
$$;


CREATE OR REPLACE FUNCTION public.staff_open_fresh_practice_cycle(
  p_student_id uuid,
  p_license_category text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_current uuid;
  v_next uuid;
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_school_staff() THEN
    RAISE EXCEPTION 'only school staff can open a fresh practice cycle';
  END IF;
  IF p_student_id IS NULL THEN
    RAISE EXCEPTION 'student required';
  END IF;
  IF p_license_category NOT IN ('A12', 'D1') THEN
    RAISE EXCEPTION 'unsupported license category';
  END IF;

  -- Chiude il ciclo aperto, se presente. Storico (progress/review/results) resta.
  SELECT id INTO v_current
  FROM public.practice_cycles
  WHERE student_id = p_student_id
    AND license_category = p_license_category
    AND closed_at IS NULL
  FOR UPDATE;

  IF v_current IS NOT NULL THEN
    UPDATE public.practice_cycles
    SET closed_at = now()
    WHERE id = v_current
      AND closed_at IS NULL;

    -- Eventuali richieste pendenti sul ciclo chiuso non restano appesa.
    UPDATE public.practice_cycle_requests
    SET status = 'rejected'
    WHERE cycle_id = v_current
      AND status = 'pending';
  END IF;

  -- Nuovo ciclo vuoto: watermark e reconciled a now() evitano reimport di eventi vecchi.
  INSERT INTO public.practice_cycles (
    student_id,
    license_category,
    opened_by,
    previous_cycle_id,
    lesson_review_synced_at,
    reconciled_at
  ) VALUES (
    p_student_id,
    p_license_category,
    auth.uid(),
    v_current,
    now(),
    now()
  )
  RETURNING id INTO v_next;

  RETURN v_next;
END;
$$;

-- Scheda pratica: risposta corretta recupera errori attivi (Scenario D),
-- senza secondo canale Flutter e senza doppio conteggio (submission idempotente).
CREATE OR REPLACE FUNCTION public.record_practice_sheet(
  p_license_category text,
  p_submission_id uuid,
  p_answers jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_cycle uuid;
  v_elem jsonb;
  v_qid uuid;
  v_sel text;
  v_correct text;
  v_topic integer;
  v_inserted uuid;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'authentication required';
  END IF;
  IF p_license_category NOT IN ('A12', 'D1') THEN
    RAISE EXCEPTION 'unsupported license category';
  END IF;
  IF p_submission_id IS NULL OR p_answers IS NULL OR jsonb_typeof(p_answers) <> 'array' THEN
    RAISE EXCEPTION 'invalid practice sheet payload';
  END IF;

  PERFORM public.fetch_practice_cycle_state(p_license_category);
  SELECT id INTO v_cycle
  FROM public.practice_cycles
  WHERE student_id = v_uid
    AND license_category = p_license_category
    AND closed_at IS NULL
  FOR UPDATE;

  INSERT INTO public.practice_recorded_submissions (cycle_id, submission_id, kind)
  VALUES (v_cycle, p_submission_id, 'sheet')
  ON CONFLICT DO NOTHING
  RETURNING submission_id INTO v_inserted;
  IF v_inserted IS NULL THEN
    RETURN public.fetch_practice_cycle_state(p_license_category);
  END IF;

  FOR v_elem IN SELECT value FROM jsonb_array_elements(p_answers)
  LOOP
    -- Solo risposte persistite: visualizzazione / abbandono senza opzione non conta.
    IF coalesce(v_elem ->> 'selected_option', '') = '' THEN
      CONTINUE;
    END IF;
    v_qid := (v_elem ->> 'question_id')::uuid;
    v_sel := upper(btrim(v_elem ->> 'selected_option'));
    IF v_sel NOT IN ('A', 'B', 'C') THEN
      RAISE EXCEPTION 'invalid selected option';
    END IF;
    SELECT q.correct_option::text, COALESCE(q.lesson_number, 0)
      INTO v_correct, v_topic
    FROM public.questions q
    WHERE q.id = v_qid
      AND q.license_category = p_license_category;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'question not in category';
    END IF;
    INSERT INTO public.practice_question_progress (
      cycle_id, question_id, topic, completed_at, submission_id
    ) VALUES (
      v_cycle, v_qid, v_topic, now(), p_submission_id
    )
    ON CONFLICT DO NOTHING;
    IF v_sel IS DISTINCT FROM v_correct THEN
      INSERT INTO public.practice_review_items (
        cycle_id, question_id, student_id, topic, wrong_count,
        last_wrong_at, status, source
      ) VALUES (
        v_cycle, v_qid, v_uid, v_topic, 1, now(), 'active', 'multischeda'
      )
      ON CONFLICT (cycle_id, question_id) DO UPDATE
      SET wrong_count = public.practice_review_items.wrong_count + 1,
          last_wrong_at = now(),
          status = 'active',
          recovered_at = NULL,
          source = CASE
            WHEN public.practice_review_items.source = 'lesson' THEN 'both'
            ELSE public.practice_review_items.source
          END;
    ELSE
      UPDATE public.practice_review_items
      SET status = 'recovered',
          recovered_at = now()
      WHERE cycle_id = v_cycle
        AND question_id = v_qid
        AND status = 'active';
    END IF;
  END LOOP;

  RETURN public.fetch_practice_cycle_state(p_license_category);
END;
$$;

-- Nuovo ciclo da richiesta allievo: watermark + reconciled evitano reimport storico.
CREATE OR REPLACE FUNCTION public.activate_practice_cycle(
  p_student_id uuid,
  p_license_category text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_request uuid;
  v_current uuid;
  v_next uuid;
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_school_staff() THEN
    RAISE EXCEPTION 'only school staff can open a practice cycle';
  END IF;
  IF p_license_category NOT IN ('A12', 'D1') THEN
    RAISE EXCEPTION 'unsupported license category';
  END IF;

  SELECT id, cycle_id INTO v_request, v_current
  FROM public.practice_cycle_requests
  WHERE student_id = p_student_id
    AND license_category = p_license_category
    AND status = 'pending'
  ORDER BY requested_at
  LIMIT 1
  FOR UPDATE;

  IF v_request IS NULL THEN
    SELECT id INTO v_next
    FROM public.practice_cycles
    WHERE student_id = p_student_id
      AND license_category = p_license_category
      AND closed_at IS NULL;
    IF v_next IS NULL THEN
      RAISE EXCEPTION 'no pending practice cycle request';
    END IF;
    RETURN v_next;
  END IF;

  UPDATE public.practice_cycles
  SET closed_at = now()
  WHERE id = v_current
    AND closed_at IS NULL;

  INSERT INTO public.practice_cycles (
    student_id, license_category, opened_by, previous_cycle_id,
    lesson_review_synced_at, reconciled_at
  ) VALUES (
    p_student_id, p_license_category, auth.uid(), v_current, now(), now()
  )
  RETURNING id INTO v_next;

  -- Ripasso errori: si trasferisce al nuovo ciclo (percorso richiesto dall'allievo).
  INSERT INTO public.practice_review_items (
    cycle_id, question_id, student_id, topic, wrong_count,
    last_wrong_at, status, recovered_at, source
  )
  SELECT v_next, question_id, student_id, topic, wrong_count,
         last_wrong_at, status, recovered_at, source
  FROM public.practice_review_items
  WHERE cycle_id = v_current;

  UPDATE public.practice_cycle_requests
  SET status = 'approved'
  WHERE id = v_request
    AND status = 'pending';

  RETURN v_next;
END;
$$;

REVOKE ALL ON FUNCTION public.staff_open_fresh_practice_cycle(uuid, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.staff_open_fresh_practice_cycle(uuid, text) TO authenticated;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    REVOKE ALL ON FUNCTION public.staff_open_fresh_practice_cycle(uuid, text) FROM anon;
  END IF;
END
$$;

-- Multischeda: accetta schede progressive 1..max (ultima parziale).
CREATE OR REPLACE FUNCTION public.submit_multi_topic_quiz_attempt(p_client_submission_id uuid, p_session_id uuid, p_license_category text, p_lesson_numbers integer[], p_sheet_index integer, p_total_sheets integer, p_started_at timestamp with time zone, p_duration_seconds integer, p_answers jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_uid uuid;
  v_category text;
  v_lessons integer[];
  v_student_id uuid;
  v_access_category text;
  v_existing public.multi_topic_quiz_attempts%ROWTYPE;
  v_attempt_id uuid;
  v_fingerprint text;
  v_completed_at timestamptz;
  v_correct integer := 0;
  v_wrong integer := 0;
  v_unanswered integer := 0;
  v_expected_questions integer;
  v_answer_count integer;
  v_distinct_positions integer;
  v_distinct_questions integer;
  v_invalid_option_count integer;
  v_invalid_position_count integer;
  v_missing_question_count integer;
  v_category_mismatch_count integer;
  v_lesson_mismatch_count integer;
  v_locked_lesson_count integer;
  v_constraint_name text;
  v_elem jsonb;
  v_pos_text text;
  v_qid_text text;
  v_sel_raw jsonb;
  v_position integer;
  v_question_id uuid;
  v_selected_option text;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'not_authenticated';
  END IF;

  IF p_client_submission_id IS NULL THEN
    RAISE EXCEPTION 'client_submission_id_required';
  END IF;

  IF p_session_id IS NULL THEN
    RAISE EXCEPTION 'session_id_required';
  END IF;

  v_category := NULLIF(btrim(p_license_category), '');
  IF v_category IS NULL OR v_category NOT IN ('A12', 'D1') THEN
    RAISE EXCEPTION 'invalid_license_category';
  END IF;

  -- Allineato a LessonQuizRules Flutter / submit_exam_quiz_attempt.
  IF v_category = 'A12' THEN
    v_expected_questions := 20;
  ELSE
    v_expected_questions := 15;
  END IF;

  IF p_lesson_numbers IS NULL
     OR NOT public.multi_topic_lesson_numbers_valid(p_lesson_numbers) THEN
    RAISE EXCEPTION 'invalid_lesson_numbers';
  END IF;

  SELECT array_agg(n ORDER BY n)
  INTO v_lessons
  FROM unnest(p_lesson_numbers) AS u(n);

  IF p_sheet_index IS NULL OR p_sheet_index < 1 THEN
    RAISE EXCEPTION 'invalid_sheet_index';
  END IF;

  IF p_total_sheets IS NULL
     OR p_total_sheets < 1
     OR p_total_sheets < p_sheet_index THEN
    RAISE EXCEPTION 'invalid_total_sheets';
  END IF;

  IF p_started_at IS NULL THEN
    RAISE EXCEPTION 'started_at_required';
  END IF;

  IF p_duration_seconds IS NULL OR p_duration_seconds < 0 THEN
    RAISE EXCEPTION 'invalid_duration_seconds';
  END IF;

  IF p_answers IS NULL OR jsonb_typeof(p_answers) <> 'array' THEN
    RAISE EXCEPTION 'invalid_answers_payload';
  END IF;

  -- P0: ultima scheda progressiva può essere più corta (1..max).
  v_answer_count := jsonb_array_length(p_answers);
  IF v_answer_count < 1 OR v_answer_count > v_expected_questions THEN
    RAISE EXCEPTION 'invalid_answer_count';
  END IF;
  -- Da qui v_expected_questions = dimensione effettiva della scheda inviata.
  v_expected_questions := v_answer_count;

  DROP TABLE IF EXISTS pg_temp.tmp_multi_topic_submit_answers;

  CREATE TEMP TABLE tmp_multi_topic_submit_answers (
    position integer NOT NULL,
    question_id uuid NOT NULL,
    selected_option text
  ) ON COMMIT DROP;

  FOR v_elem IN
    SELECT value
    FROM jsonb_array_elements(p_answers) AS t(value)
  LOOP
    IF jsonb_typeof(v_elem) <> 'object' THEN
      RAISE EXCEPTION 'invalid_answers_payload';
    END IF;

    IF NOT (v_elem ? 'position')
       OR (v_elem -> 'position') IS NULL
       OR jsonb_typeof(v_elem -> 'position') = 'null' THEN
      RAISE EXCEPTION 'invalid_answer_positions';
    END IF;

    v_pos_text := v_elem ->> 'position';
    IF v_pos_text IS NULL OR v_pos_text !~ '^[0-9]+$' THEN
      RAISE EXCEPTION 'invalid_answer_positions';
    END IF;

    v_position := v_pos_text::integer;
    IF v_position < 1 OR v_position > v_expected_questions THEN
      RAISE EXCEPTION 'invalid_answer_positions';
    END IF;

    IF NOT (v_elem ? 'question_id')
       OR (v_elem -> 'question_id') IS NULL
       OR jsonb_typeof(v_elem -> 'question_id') = 'null' THEN
      RAISE EXCEPTION 'invalid_question_id';
    END IF;

    IF jsonb_typeof(v_elem -> 'question_id') <> 'string' THEN
      RAISE EXCEPTION 'invalid_question_id';
    END IF;

    v_qid_text := NULLIF(btrim(v_elem ->> 'question_id'), '');
    IF v_qid_text IS NULL
       OR v_qid_text !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN
      RAISE EXCEPTION 'invalid_question_id';
    END IF;

    v_question_id := v_qid_text::uuid;

    IF v_elem ? 'selected_option' THEN
      v_sel_raw := v_elem -> 'selected_option';
      IF v_sel_raw IS NULL OR jsonb_typeof(v_sel_raw) = 'null' THEN
        v_selected_option := NULL;
      ELSIF jsonb_typeof(v_sel_raw) <> 'string' THEN
        RAISE EXCEPTION 'invalid_answers_shape';
      ELSE
        v_selected_option := NULLIF(upper(btrim(v_elem ->> 'selected_option')), '');
        IF v_selected_option IS NOT NULL
           AND v_selected_option NOT IN ('A', 'B', 'C') THEN
          RAISE EXCEPTION 'invalid_answers_shape';
        END IF;
      END IF;
    ELSE
      v_selected_option := NULL;
    END IF;

    INSERT INTO tmp_multi_topic_submit_answers (
      position, question_id, selected_option
    )
    VALUES (v_position, v_question_id, v_selected_option);
  END LOOP;

  SELECT count(*)::integer,
         count(DISTINCT position)::integer,
         count(DISTINCT question_id)::integer,
         count(*) FILTER (
           WHERE position < 1 OR position > v_expected_questions
         )::integer,
         count(*) FILTER (
           WHERE selected_option IS NOT NULL
             AND selected_option NOT IN ('A', 'B', 'C')
         )::integer
  INTO v_answer_count,
       v_distinct_positions,
       v_distinct_questions,
       v_invalid_position_count,
       v_invalid_option_count
  FROM tmp_multi_topic_submit_answers;

  IF v_answer_count <> v_expected_questions
     OR v_distinct_positions <> v_expected_questions
     OR v_distinct_questions <> v_expected_questions
     OR v_invalid_position_count > 0
     OR v_invalid_option_count > 0 THEN
    RAISE EXCEPTION 'invalid_answers_shape';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM generate_series(1, v_expected_questions) AS expected(position)
    LEFT JOIN tmp_multi_topic_submit_answers t
      ON t.position = expected.position
    WHERE t.position IS NULL
  ) THEN
    RAISE EXCEPTION 'invalid_answer_positions';
  END IF;

  SELECT encode(
    extensions.digest(
      jsonb_build_object(
        'license_category', v_category,
        'session_id', p_session_id,
        'sheet_index', p_sheet_index,
        'total_sheets', p_total_sheets,
        'lesson_numbers', to_jsonb(v_lessons),
        'started_at', p_started_at,
        'duration_seconds', p_duration_seconds,
        'answers', coalesce(
          (
            SELECT jsonb_agg(
              jsonb_build_object(
                'position', t.position,
                'question_id', t.question_id,
                'selected_option', t.selected_option
              )
              ORDER BY t.position
            )
            FROM tmp_multi_topic_submit_answers t
          ),
          '[]'::jsonb
        )
      )::text,
      'sha256'::text
    ),
    'hex'
  )
  INTO v_fingerprint;

  -- Lock tecnico (token) + semantico (session+sheet).
  PERFORM pg_advisory_xact_lock(
    hashtextextended(
      'multi_topic_quiz_submit:' || v_uid::text || ':' || p_client_submission_id::text,
      0
    )
  );
  PERFORM pg_advisory_xact_lock(
    hashtextextended(
      'multi_topic_quiz_submit_sheet:' || v_uid::text || ':' ||
      p_session_id::text || ':' || p_sheet_index::text,
      0
    )
  );

  -- 1) Retry tecnico sullo stesso client_submission_id.
  SELECT *
  INTO v_existing
  FROM public.multi_topic_quiz_attempts a
  WHERE a.user_id = v_uid
    AND a.client_submission_id = p_client_submission_id;

  IF FOUND THEN
    IF v_existing.payload_fingerprint IS DISTINCT FROM v_fingerprint THEN
      RAISE EXCEPTION 'idempotency_conflict';
    END IF;

    RETURN jsonb_build_object(
      'attempt_id', v_existing.id,
      'session_id', v_existing.session_id,
      'sheet_index', v_existing.sheet_index,
      'total_sheets', v_existing.total_sheets,
      'license_category', v_existing.license_category,
      'lesson_numbers', to_jsonb(v_existing.lesson_numbers),
      'completed_at', v_existing.completed_at,
      'duration_seconds', v_existing.duration_seconds,
      'total_questions', v_existing.total_questions,
      'correct_count', v_existing.correct_count,
      'wrong_count', v_existing.wrong_count,
      'unanswered_count', v_existing.unanswered_count,
      'idempotent', true
    );
  END IF;

  -- 2) Retry semantico: stesso session+sheet, eventuale token diverso.
  SELECT *
  INTO v_existing
  FROM public.multi_topic_quiz_attempts a
  WHERE a.user_id = v_uid
    AND a.session_id = p_session_id
    AND a.sheet_index = p_sheet_index;

  IF FOUND THEN
    IF v_existing.payload_fingerprint IS DISTINCT FROM v_fingerprint THEN
      RAISE EXCEPTION 'session_sheet_conflict';
    END IF;

    RETURN jsonb_build_object(
      'attempt_id', v_existing.id,
      'session_id', v_existing.session_id,
      'sheet_index', v_existing.sheet_index,
      'total_sheets', v_existing.total_sheets,
      'license_category', v_existing.license_category,
      'lesson_numbers', to_jsonb(v_existing.lesson_numbers),
      'completed_at', v_existing.completed_at,
      'duration_seconds', v_existing.duration_seconds,
      'total_questions', v_existing.total_questions,
      'correct_count', v_existing.correct_count,
      'wrong_count', v_existing.wrong_count,
      'unanswered_count', v_existing.unanswered_count,
      'idempotent', true
    );
  END IF;

  SELECT s.id
  INTO v_student_id
  FROM public.students s
  WHERE s.user_id = v_uid;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'student_not_found';
  END IF;

  v_access_category := CASE v_category
    WHEN 'A12' THEN 'motore'
    WHEN 'D1' THEN 'd1'
  END;

  SELECT count(*)::integer
  INTO v_locked_lesson_count
  FROM unnest(v_lessons) AS u(lesson_number)
  WHERE NOT EXISTS (
    SELECT 1
    FROM public.lesson_quiz_sheet_unlocks urow
    WHERE urow.student_id = v_student_id
      AND urow.license_category = v_access_category
      AND urow.lesson_number = u.lesson_number
      AND urow.unlocked = true
  );

  IF v_locked_lesson_count > 0 THEN
    RAISE EXCEPTION 'multi_topic_access_denied';
  END IF;

  SELECT count(*) FILTER (WHERE q.id IS NULL)::integer,
         count(*) FILTER (
           WHERE q.license_category IS DISTINCT FROM v_category
         )::integer,
         count(*) FILTER (
           WHERE q.lesson_number IS NULL
             OR NOT (q.lesson_number = ANY (v_lessons))
         )::integer
  INTO v_missing_question_count,
       v_category_mismatch_count,
       v_lesson_mismatch_count
  FROM tmp_multi_topic_submit_answers t
  LEFT JOIN public.questions q ON q.id = t.question_id;

  IF v_missing_question_count > 0 THEN
    RAISE EXCEPTION 'question_not_found';
  END IF;

  IF v_category_mismatch_count > 0 THEN
    RAISE EXCEPTION 'question_category_mismatch';
  END IF;

  IF v_lesson_mismatch_count > 0 THEN
    RAISE EXCEPTION 'question_lesson_mismatch';
  END IF;

  v_completed_at := now();

  SELECT
    count(*) FILTER (
      WHERE t.selected_option IS NOT NULL
        AND t.selected_option = q.correct_option::text
    )::integer,
    count(*) FILTER (
      WHERE t.selected_option IS NOT NULL
        AND t.selected_option IS DISTINCT FROM q.correct_option::text
    )::integer,
    count(*) FILTER (WHERE t.selected_option IS NULL)::integer
  INTO v_correct, v_wrong, v_unanswered
  FROM tmp_multi_topic_submit_answers t
  INNER JOIN public.questions q ON q.id = t.question_id;

  BEGIN
    INSERT INTO public.multi_topic_quiz_attempts (
      user_id,
      client_submission_id,
      session_id,
      license_category,
      lesson_numbers,
      sheet_index,
      total_sheets,
      total_questions,
      correct_count,
      wrong_count,
      unanswered_count,
      started_at,
      completed_at,
      duration_seconds,
      payload_fingerprint
    )
    VALUES (
      v_uid,
      p_client_submission_id,
      p_session_id,
      v_category,
      v_lessons,
      p_sheet_index,
      p_total_sheets,
      v_expected_questions,
      v_correct,
      v_wrong,
      v_unanswered,
      p_started_at,
      v_completed_at,
      p_duration_seconds,
      v_fingerprint
    )
    RETURNING id INTO v_attempt_id;

    INSERT INTO public.multi_topic_quiz_attempt_answers (
      attempt_id,
      position,
      question_id,
      prompt_snapshot,
      option_a_snapshot,
      option_b_snapshot,
      option_c_snapshot,
      image_path_snapshot,
      explanation_snapshot,
      lesson_number_snapshot,
      selected_option,
      correct_option,
      is_correct
    )
    SELECT
      v_attempt_id,
      t.position,
      t.question_id,
      q.prompt,
      q.option_a,
      q.option_b,
      q.option_c,
      q.image_path,
      q.explanation,
      q.lesson_number,
      t.selected_option,
      q.correct_option::text,
      (
        t.selected_option IS NOT NULL
        AND t.selected_option = q.correct_option::text
      )
    FROM tmp_multi_topic_submit_answers t
    INNER JOIN public.questions q ON q.id = t.question_id
    ORDER BY t.position;
  EXCEPTION
    WHEN unique_violation THEN
      GET STACKED DIAGNOSTICS
        v_constraint_name = CONSTRAINT_NAME;

      IF v_constraint_name = 'multi_topic_quiz_attempts_user_submission_uq' THEN
        SELECT *
        INTO v_existing
        FROM public.multi_topic_quiz_attempts a
        WHERE a.user_id = v_uid
          AND a.client_submission_id = p_client_submission_id;

        IF NOT FOUND THEN
          RAISE EXCEPTION 'multi_topic_submit_conflict';
        END IF;

        IF v_existing.payload_fingerprint IS DISTINCT FROM v_fingerprint THEN
          RAISE EXCEPTION 'idempotency_conflict';
        END IF;

        RETURN jsonb_build_object(
          'attempt_id', v_existing.id,
          'session_id', v_existing.session_id,
          'sheet_index', v_existing.sheet_index,
          'total_sheets', v_existing.total_sheets,
          'license_category', v_existing.license_category,
          'lesson_numbers', to_jsonb(v_existing.lesson_numbers),
          'completed_at', v_existing.completed_at,
          'duration_seconds', v_existing.duration_seconds,
          'total_questions', v_existing.total_questions,
          'correct_count', v_existing.correct_count,
          'wrong_count', v_existing.wrong_count,
          'unanswered_count', v_existing.unanswered_count,
          'idempotent', true
        );
      END IF;

      IF v_constraint_name = 'multi_topic_quiz_attempts_user_session_sheet_uq' THEN
        SELECT *
        INTO v_existing
        FROM public.multi_topic_quiz_attempts a
        WHERE a.user_id = v_uid
          AND a.session_id = p_session_id
          AND a.sheet_index = p_sheet_index;

        IF NOT FOUND THEN
          RAISE EXCEPTION 'multi_topic_submit_conflict';
        END IF;

        IF v_existing.payload_fingerprint IS DISTINCT FROM v_fingerprint THEN
          RAISE EXCEPTION 'session_sheet_conflict';
        END IF;

        RETURN jsonb_build_object(
          'attempt_id', v_existing.id,
          'session_id', v_existing.session_id,
          'sheet_index', v_existing.sheet_index,
          'total_sheets', v_existing.total_sheets,
          'license_category', v_existing.license_category,
          'lesson_numbers', to_jsonb(v_existing.lesson_numbers),
          'completed_at', v_existing.completed_at,
          'duration_seconds', v_existing.duration_seconds,
          'total_questions', v_existing.total_questions,
          'correct_count', v_existing.correct_count,
          'wrong_count', v_existing.wrong_count,
          'unanswered_count', v_existing.unanswered_count,
          'idempotent', true
        );
      END IF;

      RAISE;
  END;

  RETURN jsonb_build_object(
    'attempt_id', v_attempt_id,
    'session_id', p_session_id,
    'sheet_index', p_sheet_index,
    'total_sheets', p_total_sheets,
    'license_category', v_category,
    'lesson_numbers', to_jsonb(v_lessons),
    'completed_at', v_completed_at,
    'duration_seconds', p_duration_seconds,
    'total_questions', v_expected_questions,
    'correct_count', v_correct,
    'wrong_count', v_wrong,
    'unanswered_count', v_unanswered,
    'idempotent', false
  );
END;
$function$
