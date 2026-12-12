-- Admin inbox: nuova registrazione app (da verificare).
-- NON applicata automaticamente. Apply solo con autorizzazione (staging prima).
-- Nessun backfill di students esistenti.
-- Nessuna pratica / registro.

BEGIN;

CREATE TABLE IF NOT EXISTS public.admin_inbox_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  event_type text NOT NULL
    CHECK (event_type IN ('registration_pending_review')),
  student_id uuid NOT NULL
    REFERENCES public.students (id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  read_at timestamptz,
  handled_at timestamptz,
  read_by uuid REFERENCES auth.users (id) ON DELETE SET NULL,
  handled_by uuid REFERENCES auth.users (id) ON DELETE SET NULL,
  CONSTRAINT admin_inbox_events_read_order_chk
    CHECK (read_at IS NULL OR read_at >= created_at),
  CONSTRAINT admin_inbox_events_handled_order_chk
    CHECK (handled_at IS NULL OR handled_at >= created_at),
  CONSTRAINT admin_inbox_events_event_student_uq
    UNIQUE (event_type, student_id)
);

COMMENT ON TABLE public.admin_inbox_events IS
  'Inbox amministrativa persistente. registration_pending_review creato solo da RPC registrazione app. Nessun backfill.';

CREATE INDEX IF NOT EXISTS admin_inbox_events_open_created_idx
  ON public.admin_inbox_events (created_at DESC)
  WHERE handled_at IS NULL;

CREATE INDEX IF NOT EXISTS admin_inbox_events_student_idx
  ON public.admin_inbox_events (student_id);

ALTER TABLE public.admin_inbox_events ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS admin_inbox_events_staff_all ON public.admin_inbox_events;
CREATE POLICY admin_inbox_events_staff_all
  ON public.admin_inbox_events
  FOR ALL
  TO authenticated
  USING (public.is_school_staff())
  WITH CHECK (public.is_school_staff());

REVOKE ALL ON TABLE public.admin_inbox_events FROM PUBLIC;
REVOKE ALL ON TABLE public.admin_inbox_events FROM anon;
REVOKE ALL ON TABLE public.admin_inbox_events FROM authenticated;
GRANT SELECT, UPDATE ON TABLE public.admin_inbox_events TO authenticated;
GRANT ALL ON TABLE public.admin_inbox_events TO service_role;

-- RPC: corpo allineato allo staging live + INSERT inbox idempotente.
CREATE OR REPLACE FUNCTION public.register_student_app_e164(
  p_first_name text,
  p_last_name text,
  p_phone_e164 text,
  p_phone_country_iso2 text,
  p_email text,
  p_enrolled_course_path text,
  p_enrolled_license_category text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_uid uuid;
  v_id uuid;
  v_has_auth_user_id boolean;
  v_phone text;
  v_iso2 text;
  v_status text;
  v_normalized_iso2 text;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'not_authenticated';
  END IF;
  -- Session kill PC solo se la funzione esiste. Una PERFORM statica
  -- rompe ogni registrazione (42883) finché i draft 20261127 non sono applicati.
  IF to_regprocedure('public.device_login_require_access()') IS NOT NULL THEN
    EXECUTE 'SELECT public.device_login_require_access()';
  END IF;

  SELECT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'students'
      AND column_name = 'auth_user_id'
  ) INTO v_has_auth_user_id;

  IF EXISTS (SELECT 1 FROM public.students WHERE user_id = v_uid) THEN
    RAISE EXCEPTION 'student_already_registered';
  END IF;

  IF v_has_auth_user_id AND EXISTS (
    SELECT 1 FROM public.students WHERE auth_user_id = v_uid
  ) THEN
    RAISE EXCEPTION 'student_already_registered';
  END IF;

  IF p_enrolled_course_path IS NULL OR p_enrolled_course_path NOT IN (
    'entro_12_miglia', 'd1', 'entro_12_miglia_vela'
  ) THEN
    RAISE EXCEPTION 'invalid_enrolled_course_path';
  END IF;

  IF p_enrolled_license_category IS NULL OR p_enrolled_license_category NOT IN (
    'motore', 'vela', 'd1'
  ) THEN
    RAISE EXCEPTION 'invalid_enrolled_license_category';
  END IF;

  SELECT n.phone_e164, n.phone_country_iso2, n.status
  INTO v_phone, v_iso2, v_status
  FROM public.normalize_student_phone_input(p_phone_e164) AS n;

  IF v_status = 'ambiguous' THEN
    RAISE EXCEPTION 'invalid_phone';
  END IF;

  IF v_phone IS NOT NULL AND v_status LIKE 'converted_it_%' THEN
    RAISE EXCEPTION 'invalid_phone_e164_required';
  END IF;

  IF v_phone IS NOT NULL AND v_phone !~ '^\+[1-9][0-9]{7,14}$' THEN
    RAISE EXCEPTION 'invalid_phone';
  END IF;

  v_normalized_iso2 := nullif(btrim(coalesce(p_phone_country_iso2, '')), '');
  IF v_normalized_iso2 IS NOT NULL THEN
    v_normalized_iso2 := upper(v_normalized_iso2);
    IF v_normalized_iso2 !~ '^[A-Z]{2}$' THEN
      RAISE EXCEPTION 'invalid_phone_country_iso2';
    END IF;
  END IF;

  IF v_normalized_iso2 IS NULL AND v_iso2 IS NOT NULL THEN
    v_normalized_iso2 := v_iso2;
  END IF;

  IF v_has_auth_user_id THEN
    INSERT INTO public.students (
      user_id,
      auth_user_id,
      first_name,
      last_name,
      phone,
      phone_country_iso2,
      email,
      enrolled_course_path,
      enrolled_license_category,
      registration_status,
      onboarding_status
    )
    VALUES (
      v_uid,
      v_uid,
      trim(p_first_name),
      trim(p_last_name),
      v_phone,
      v_normalized_iso2,
      lower(trim(p_email)),
      p_enrolled_course_path,
      p_enrolled_license_category,
      'pending',
      'pending_review'
    )
    RETURNING id INTO v_id;
  ELSE
    INSERT INTO public.students (
      user_id,
      first_name,
      last_name,
      phone,
      phone_country_iso2,
      email,
      enrolled_course_path,
      enrolled_license_category,
      registration_status,
      onboarding_status
    )
    VALUES (
      v_uid,
      trim(p_first_name),
      trim(p_last_name),
      v_phone,
      v_normalized_iso2,
      lower(trim(p_email)),
      p_enrolled_course_path,
      p_enrolled_license_category,
      'pending',
      'pending_review'
    )
    RETURNING id INTO v_id;
  END IF;

  INSERT INTO public.school_user_roles (user_id, role, student_id)
  VALUES (v_uid, 'student', v_id);

  INSERT INTO public.admin_inbox_events (event_type, student_id)
  VALUES ('registration_pending_review', v_id)
  ON CONFLICT (event_type, student_id) DO NOTHING;

  RETURN v_id;
END;
$function$;

COMMENT ON FUNCTION public.register_student_app_e164(
  text, text, text, text, text, text, text
) IS
  'Registrazione app E.164. Crea students pending/pending_review + ruolo student + inbox registration_pending_review. Nessuna pratica.';

REVOKE ALL ON FUNCTION public.register_student_app_e164(
  text, text, text, text, text, text, text
) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.register_student_app_e164(
  text, text, text, text, text, text, text
) FROM anon;
GRANT EXECUTE ON FUNCTION public.register_student_app_e164(
  text, text, text, text, text, text, text
) TO authenticated;
GRANT EXECUTE ON FUNCTION public.register_student_app_e164(
  text, text, text, text, text, text, text
) TO service_role;

COMMIT;
