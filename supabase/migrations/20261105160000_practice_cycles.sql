-- Cicli di esercitazione progressiva.
-- Non applicata in produzione in questa sessione.
-- Non modifica quiz_results, quiz_attempt_answers, exam_quiz_attempts
-- né le multischede già concluse.
--
-- Rollback manuale, solo su un database di prova:
--   DROP FUNCTION IF EXISTS public.list_practice_cycle_requests();
--   DROP FUNCTION IF EXISTS public.reject_practice_cycle_request(uuid);
--   DROP FUNCTION IF EXISTS public.activate_practice_cycle(uuid, text);
--   DROP FUNCTION IF EXISTS public.request_new_practice_cycle(text);
--   DROP FUNCTION IF EXISTS public.record_practice_review(text, uuid, jsonb);
--   DROP FUNCTION IF EXISTS public.record_practice_sheet(text, uuid, jsonb);
--   DROP FUNCTION IF EXISTS public.fetch_practice_cycle_state(text);
--   DROP TABLE IF EXISTS public.practice_imported_events;
--   DROP TABLE IF EXISTS public.practice_recorded_submissions;
--   DROP TABLE IF EXISTS public.practice_cycle_requests;
--   DROP TABLE IF EXISTS public.practice_review_items;
--   DROP TABLE IF EXISTS public.practice_question_progress;
--   DROP TABLE IF EXISTS public.practice_cycles;

CREATE TABLE IF NOT EXISTS public.practice_cycles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  student_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE RESTRICT,
  license_category text NOT NULL CHECK (license_category IN ('A12', 'D1')),
  opened_at timestamptz NOT NULL DEFAULT now(),
  closed_at timestamptz,
  opened_by uuid REFERENCES auth.users (id),
  previous_cycle_id uuid REFERENCES public.practice_cycles (id),
  reconciled_at timestamptz,
  lesson_review_synced_at timestamptz
);

CREATE UNIQUE INDEX IF NOT EXISTS practice_cycles_one_open
  ON public.practice_cycles (student_id, license_category)
  WHERE closed_at IS NULL;

CREATE TABLE IF NOT EXISTS public.practice_question_progress (
  cycle_id uuid NOT NULL REFERENCES public.practice_cycles (id) ON DELETE RESTRICT,
  question_id uuid NOT NULL REFERENCES public.questions (id) ON DELETE RESTRICT,
  topic integer NOT NULL,
  completed_at timestamptz NOT NULL,
  submission_id uuid NOT NULL,
  PRIMARY KEY (cycle_id, question_id)
);

CREATE TABLE IF NOT EXISTS public.practice_review_items (
  cycle_id uuid NOT NULL REFERENCES public.practice_cycles (id) ON DELETE RESTRICT,
  question_id uuid NOT NULL REFERENCES public.questions (id) ON DELETE RESTRICT,
  student_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE RESTRICT,
  topic integer NOT NULL,
  wrong_count integer NOT NULL CHECK (wrong_count >= 1),
  last_wrong_at timestamptz NOT NULL,
  status text NOT NULL CHECK (status IN ('active', 'recovered')),
  recovered_at timestamptz,
  source text NOT NULL CHECK (source IN ('multischeda', 'lesson', 'both')),
  PRIMARY KEY (cycle_id, question_id)
);

CREATE INDEX IF NOT EXISTS practice_review_items_student_status
  ON public.practice_review_items (student_id, status);

CREATE TABLE IF NOT EXISTS public.practice_cycle_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  student_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE RESTRICT,
  license_category text NOT NULL CHECK (license_category IN ('A12', 'D1')),
  cycle_id uuid NOT NULL REFERENCES public.practice_cycles (id) ON DELETE RESTRICT,
  requested_at timestamptz NOT NULL DEFAULT now(),
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'approved', 'rejected')),
  UNIQUE (student_id, license_category, cycle_id)
);

CREATE UNIQUE INDEX IF NOT EXISTS practice_cycle_requests_one_pending
  ON public.practice_cycle_requests (student_id, license_category)
  WHERE status = 'pending';

CREATE TABLE IF NOT EXISTS public.practice_recorded_submissions (
  cycle_id uuid NOT NULL REFERENCES public.practice_cycles (id) ON DELETE RESTRICT,
  submission_id uuid NOT NULL,
  kind text NOT NULL CHECK (kind IN ('sheet', 'review')),
  PRIMARY KEY (cycle_id, submission_id)
);

-- Identità stabile di un evento già importato (scheda lezione).
-- Non contiene il testo della risposta: solo ciclo e chiave dell'evento.
CREATE TABLE IF NOT EXISTS public.practice_imported_events (
  cycle_id uuid NOT NULL REFERENCES public.practice_cycles (id) ON DELETE RESTRICT,
  event_key text NOT NULL,
  PRIMARY KEY (cycle_id, event_key)
);

ALTER TABLE public.practice_cycles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.practice_question_progress ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.practice_review_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.practice_cycle_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.practice_recorded_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.practice_imported_events ENABLE ROW LEVEL SECURITY;

CREATE POLICY practice_cycles_own_read ON public.practice_cycles
  FOR SELECT USING (student_id = auth.uid() OR public.is_school_staff());

CREATE POLICY practice_progress_own_read ON public.practice_question_progress
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM public.practice_cycles c
      WHERE c.id = cycle_id
        AND (c.student_id = auth.uid() OR public.is_school_staff())
    )
  );

CREATE POLICY practice_review_own_read ON public.practice_review_items
  FOR SELECT USING (student_id = auth.uid() OR public.is_school_staff());

CREATE POLICY practice_requests_read ON public.practice_cycle_requests
  FOR SELECT USING (student_id = auth.uid() OR public.is_school_staff());

CREATE POLICY practice_imported_events_own_read ON public.practice_imported_events
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM public.practice_cycles c
      WHERE c.id = cycle_id
        AND (c.student_id = auth.uid() OR public.is_school_staff())
    )
  );

CREATE POLICY practice_submissions_own_read ON public.practice_recorded_submissions
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM public.practice_cycles c
      WHERE c.id = cycle_id
        AND (c.student_id = auth.uid() OR public.is_school_staff())
    )
  );

-- Nessun INSERT/UPDATE diretto: le scritture passano dalle funzioni.
REVOKE ALL ON TABLE public.practice_cycles FROM PUBLIC;
REVOKE ALL ON TABLE public.practice_question_progress FROM PUBLIC;
REVOKE ALL ON TABLE public.practice_review_items FROM PUBLIC;
REVOKE ALL ON TABLE public.practice_cycle_requests FROM PUBLIC;
REVOKE ALL ON TABLE public.practice_recorded_submissions FROM PUBLIC;
REVOKE ALL ON TABLE public.practice_imported_events FROM PUBLIC;
GRANT SELECT ON TABLE public.practice_cycles TO authenticated;
GRANT SELECT ON TABLE public.practice_question_progress TO authenticated;
GRANT SELECT ON TABLE public.practice_review_items TO authenticated;
GRANT SELECT ON TABLE public.practice_cycle_requests TO authenticated;
GRANT SELECT ON TABLE public.practice_recorded_submissions TO authenticated;
GRANT SELECT ON TABLE public.practice_imported_events TO authenticated;
REVOKE INSERT, UPDATE, DELETE ON TABLE public.practice_cycles FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON TABLE public.practice_question_progress FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON TABLE public.practice_review_items FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON TABLE public.practice_cycle_requests FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON TABLE public.practice_recorded_submissions FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON TABLE public.practice_imported_events FROM authenticated;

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
  )
  UPDATE public.practice_cycles c
  SET lesson_review_synced_at = (
    SELECT max(candidate.at) FROM candidate
  )
  WHERE c.id = v_cycle
    AND EXISTS (SELECT 1 FROM fresh)
    AND (
      EXISTS (SELECT 1 FROM upserted)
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
          source = CASE
            WHEN public.practice_review_items.source = 'lesson' THEN 'both'
            ELSE public.practice_review_items.source
          END;
    END IF;
  END LOOP;

  RETURN public.fetch_practice_cycle_state(p_license_category);
END;
$$;

CREATE OR REPLACE FUNCTION public.record_practice_review(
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
  v_inserted uuid;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'authentication required';
  END IF;
  IF p_license_category NOT IN ('A12', 'D1') THEN
    RAISE EXCEPTION 'unsupported license category';
  END IF;
  IF p_submission_id IS NULL OR p_answers IS NULL OR jsonb_typeof(p_answers) <> 'array' THEN
    RAISE EXCEPTION 'invalid practice review payload';
  END IF;

  PERFORM public.fetch_practice_cycle_state(p_license_category);
  SELECT id INTO v_cycle
  FROM public.practice_cycles
  WHERE student_id = v_uid
    AND license_category = p_license_category
    AND closed_at IS NULL
  FOR UPDATE;

  INSERT INTO public.practice_recorded_submissions (cycle_id, submission_id, kind)
  VALUES (v_cycle, p_submission_id, 'review')
  ON CONFLICT DO NOTHING
  RETURNING submission_id INTO v_inserted;
  IF v_inserted IS NULL THEN
    RETURN public.fetch_practice_cycle_state(p_license_category);
  END IF;

  FOR v_elem IN SELECT value FROM jsonb_array_elements(p_answers)
  LOOP
    IF coalesce(v_elem ->> 'selected_option', '') = '' THEN
      CONTINUE;
    END IF;
    v_qid := (v_elem ->> 'question_id')::uuid;
    v_sel := upper(btrim(v_elem ->> 'selected_option'));
    IF v_sel NOT IN ('A', 'B', 'C') THEN
      RAISE EXCEPTION 'invalid selected option';
    END IF;
    SELECT q.correct_option::text INTO v_correct
    FROM public.questions q
    WHERE q.id = v_qid
      AND q.license_category = p_license_category;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'question not in category';
    END IF;
    IF v_sel = v_correct THEN
      UPDATE public.practice_review_items
      SET status = 'recovered',
          recovered_at = now()
      WHERE cycle_id = v_cycle
        AND question_id = v_qid
        AND status = 'active';
    ELSE
      UPDATE public.practice_review_items
      SET status = 'active',
          wrong_count = wrong_count + 1,
          last_wrong_at = now()
      WHERE cycle_id = v_cycle
        AND question_id = v_qid
        AND status = 'active';
    END IF;
  END LOOP;

  RETURN public.fetch_practice_cycle_state(p_license_category);
END;
$$;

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
  WHERE q.license_category = p_license_category;

  SELECT count(*) INTO v_missing
  FROM public.questions q
  WHERE q.license_category = p_license_category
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
    lesson_review_synced_at
  ) VALUES (
    p_student_id, p_license_category, auth.uid(), v_current, now()
  )
  RETURNING id INTO v_next;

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

CREATE OR REPLACE FUNCTION public.reject_practice_cycle_request(
  p_request_id uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_status text;
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_school_staff() THEN
    RAISE EXCEPTION 'only school staff can reject a practice cycle request';
  END IF;
  SELECT status INTO v_status
  FROM public.practice_cycle_requests
  WHERE id = p_request_id
  FOR UPDATE;
  IF v_status IS NULL THEN
    RAISE EXCEPTION 'practice cycle request not found';
  END IF;
  IF v_status = 'approved' THEN
    RAISE EXCEPTION 'approved practice cycle request cannot be rejected';
  END IF;
  IF v_status = 'rejected' THEN
    RETURN;
  END IF;
  UPDATE public.practice_cycle_requests
  SET status = 'rejected'
  WHERE id = p_request_id
    AND status = 'pending';
END;
$$;

CREATE OR REPLACE FUNCTION public.list_practice_cycle_requests()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_school_staff() THEN
    RAISE EXCEPTION 'only school staff can list practice cycle requests';
  END IF;
  RETURN COALESCE((
    SELECT jsonb_agg(row_to_json(q))
    FROM (
      SELECT r.id,
             r.student_id,
             COALESCE(
               NULLIF(btrim(s.first_name || ' ' || s.last_name), ''),
               r.student_id::text
             ) AS student_name,
             r.license_category,
             r.requested_at,
             r.status,
             (
               SELECT max(p.completed_at)
               FROM public.practice_question_progress p
               WHERE p.cycle_id = r.cycle_id
             ) AS cycle_completed_at,
             (
               SELECT count(*)
               FROM public.practice_question_progress p
               WHERE p.cycle_id = r.cycle_id
             ) AS completed_count,
             (
               SELECT count(*)
               FROM public.practice_review_items i
               WHERE i.cycle_id = r.cycle_id
                 AND i.status = 'active'
             ) AS active_review_count
      FROM public.practice_cycle_requests r
      LEFT JOIN public.students s ON s.user_id = r.student_id
      ORDER BY r.requested_at DESC
    ) q
  ), '[]'::jsonb);
END;
$$;

REVOKE ALL ON FUNCTION public.fetch_practice_cycle_state(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.record_practice_sheet(text, uuid, jsonb) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.record_practice_review(text, uuid, jsonb) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.request_new_practice_cycle(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.activate_practice_cycle(uuid, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.reject_practice_cycle_request(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.list_practice_cycle_requests() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.fetch_practice_cycle_state(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_practice_sheet(text, uuid, jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_practice_review(text, uuid, jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_new_practice_cycle(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.activate_practice_cycle(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reject_practice_cycle_request(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_practice_cycle_requests() TO authenticated;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    REVOKE ALL ON TABLE public.practice_cycles FROM anon;
    REVOKE ALL ON TABLE public.practice_question_progress FROM anon;
    REVOKE ALL ON TABLE public.practice_review_items FROM anon;
    REVOKE ALL ON TABLE public.practice_cycle_requests FROM anon;
    REVOKE ALL ON TABLE public.practice_recorded_submissions FROM anon;
    REVOKE ALL ON TABLE public.practice_imported_events FROM anon;
    REVOKE ALL ON FUNCTION public.fetch_practice_cycle_state(text) FROM anon;
    REVOKE ALL ON FUNCTION public.record_practice_sheet(text, uuid, jsonb) FROM anon;
    REVOKE ALL ON FUNCTION public.record_practice_review(text, uuid, jsonb) FROM anon;
    REVOKE ALL ON FUNCTION public.request_new_practice_cycle(text) FROM anon;
    REVOKE ALL ON FUNCTION public.activate_practice_cycle(uuid, text) FROM anon;
    REVOKE ALL ON FUNCTION public.reject_practice_cycle_request(uuid) FROM anon;
    REVOKE ALL ON FUNCTION public.list_practice_cycle_requests() FROM anon;
  END IF;
END
$$;
