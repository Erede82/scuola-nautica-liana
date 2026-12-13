-- K.12B.23 — Hardening server-side registrazione app (RPC e164).
-- Solo registrazione self-service via register_student_app_e164.
-- Nessun CHECK globale su students.
-- Nessun vincolo nuovo sulle anagrafiche create dalla segreteria (INSERT staff).
-- Chiude il bypass legacy register_student_app per ruolo authenticated.
-- Apply autorizzato: STAGING prima; produzione solo con gate dedicato.

BEGIN;

-- ---------------------------------------------------------------------------
-- 1) RPC e164: campi obbligatori + email da Auth + telefono/ISO2 coerenti
-- ---------------------------------------------------------------------------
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
  v_first text;
  v_last text;
  v_auth_email text;
  v_jwt_email text;
  v_client_email text;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'not_authenticated';
  END IF;
  -- Session kill PC. Non altera la logica didattica.
  PERFORM public.device_login_require_access();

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

  -- Nome/cognome: NULL, vuoto o solo spazi → reject. Valore scritto già trim.
  v_first := nullif(
    regexp_replace(coalesce(p_first_name, ''), '^[[:space:]]+|[[:space:]]+$', '', 'g'),
    ''
  );
  v_last := nullif(
    regexp_replace(coalesce(p_last_name, ''), '^[[:space:]]+|[[:space:]]+$', '', 'g'),
    ''
  );
  IF v_first IS NULL OR v_last IS NULL THEN
    RAISE EXCEPTION 'invalid_name';
  END IF;

  -- Email canonica da auth.users (non da user_metadata client-writable).
  -- Deve coincidere con claim JWT e con p_email (anti-spoof).
  SELECT nullif(lower(btrim(coalesce(u.email, ''))), '')
  INTO v_auth_email
  FROM auth.users AS u
  WHERE u.id = v_uid;

  v_jwt_email := nullif(lower(btrim(coalesce(auth.jwt() ->> 'email', ''))), '');
  v_client_email := nullif(lower(btrim(coalesce(p_email, ''))), '');

  IF v_auth_email IS NULL
     OR length(v_auth_email) > 254
     OR v_auth_email !~ '^[a-z0-9._%+\-]+@[a-z0-9](?:[a-z0-9\-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9\-]*[a-z0-9])?)+$'
     OR v_auth_email !~ '\.[a-z]{2,}$'
     OR v_auth_email ~ '\.\.'
     OR v_auth_email ~ '@\.|\.@'
  THEN
    RAISE EXCEPTION 'invalid_email';
  END IF;

  IF v_jwt_email IS DISTINCT FROM v_auth_email
     OR v_client_email IS DISTINCT FROM v_auth_email
  THEN
    RAISE EXCEPTION 'email_mismatch';
  END IF;

  SELECT n.phone_e164, n.phone_country_iso2, n.status
  INTO v_phone, v_iso2, v_status
  FROM public.normalize_student_phone_input(p_phone_e164) AS n;

  IF v_status = 'ambiguous'
     OR v_status = 'null_or_blank'
     OR v_phone IS NULL
  THEN
    RAISE EXCEPTION 'invalid_phone';
  END IF;

  -- App richiede già E.164: rifiuta conversioni da nazionale IT.
  IF v_status LIKE 'converted_it_%' THEN
    RAISE EXCEPTION 'invalid_phone_e164_required';
  END IF;

  IF v_phone !~ '^\+[1-9][0-9]{7,14}$' THEN
    RAISE EXCEPTION 'invalid_phone';
  END IF;

  v_normalized_iso2 := nullif(btrim(coalesce(p_phone_country_iso2, '')), '');
  IF v_normalized_iso2 IS NULL THEN
    RAISE EXCEPTION 'invalid_phone_country_iso2';
  END IF;
  v_normalized_iso2 := upper(v_normalized_iso2);
  IF v_normalized_iso2 !~ '^[A-Z]{2}$' THEN
    RAISE EXCEPTION 'invalid_phone_country_iso2';
  END IF;

  -- Coerenza ISO2 ↔ numero.
  -- IT: solo cellulare +393xxxxxxxxx già in forma italian_e164.
  -- Non-IT: E.164 generico (foreign_or_other_e164), mai prefisso +39.
  IF v_normalized_iso2 = 'IT' THEN
    IF v_status IS DISTINCT FROM 'italian_e164'
       OR v_phone !~ '^\+393[0-9]{9}$'
    THEN
      RAISE EXCEPTION 'phone_country_mismatch';
    END IF;
  ELSE
    IF v_status IS DISTINCT FROM 'foreign_or_other_e164'
       OR v_phone ~ '^\+39'
    THEN
      RAISE EXCEPTION 'phone_country_mismatch';
    END IF;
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
      v_first,
      v_last,
      v_phone,
      v_normalized_iso2,
      v_auth_email,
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
      v_first,
      v_last,
      v_phone,
      v_normalized_iso2,
      v_auth_email,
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
  'Registrazione app E.164. Nome obbligatorio; email da auth.users allineata a JWT e p_email; cellulare E.164 e ISO2 obbligatori e coerenti. Crea students pending/pending_review + ruolo student + inbox registration_pending_review. Nessuna pratica. Non valida anagrafiche segreteria.';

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

-- ---------------------------------------------------------------------------
-- 2) Anti-bypass: legacy register_student_app non più usabile da client
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.register_student_app(
  p_first_name text,
  p_last_name text,
  p_phone text,
  p_email text,
  p_enrolled_course_path text,
  p_enrolled_license_category text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
BEGIN
  RAISE EXCEPTION 'deprecated_use_register_student_app_e164';
END;
$function$;

COMMENT ON FUNCTION public.register_student_app(
  text, text, text, text, text, text
) IS
  'DEPRECATED. Usare register_student_app_e164. Stub anti-bypass: alza sempre deprecated_use_register_student_app_e164.';

REVOKE ALL ON FUNCTION public.register_student_app(
  text, text, text, text, text, text
) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.register_student_app(
  text, text, text, text, text, text
) FROM anon;
REVOKE ALL ON FUNCTION public.register_student_app(
  text, text, text, text, text, text
) FROM authenticated;
-- service_role: grant mantenuto solo per eventuale tooling; lo stub rifiuta comunque.
GRANT EXECUTE ON FUNCTION public.register_student_app(
  text, text, text, text, text, text
) TO service_role;

COMMIT;
