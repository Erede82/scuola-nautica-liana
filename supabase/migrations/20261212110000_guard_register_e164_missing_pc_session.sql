-- Ripara register_student_app_e164 dopo 20261203150000.
--
-- Quella migrazione chiama public.device_login_require_access() in modo
-- statico, ma nessuna migrazione in supabase/migrations crea la funzione
-- (i draft 20261127 che la definirebbero non sono nel repo).
-- In PostgreSQL il CREATE FUNCTION riesce lo stesso: plpgsql risolve il
-- nome solo all'esecuzione. Il primo signUp dell'app crea l'utente Auth,
-- poi la RPC fallisce con 42883 (undefined_function) prima dell'INSERT su
-- students. Il client fa signOut e mostra «Registrazione non completata».
-- Il retry con la stessa email trova l'utente Auth già esistente e non
-- arriva più alla RPC: l'iscrizione resta bloccata, senza riga students.
--
-- Se la funzione PC esiste (apply successivo dei draft), il kill di sessione
-- resta attivo. Se non esiste, la registrazione procede come prima del
-- 2026-12-03. Nessun DELETE, nessun backfill.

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

  -- Solo se la funzione è stata creata. EXECUTE evita il parse statico
  -- che altrimenti fallisce l'intera RPC quando il simbolo manca.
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
  'Registrazione app E.164. Crea students pending/pending_review + ruolo student + inbox registration_pending_review. Il guard PC è dinamico: non blocca la RPC se device_login_require_access non esiste. Nessuna pratica.';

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
