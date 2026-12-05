-- Device login QR — audience admin (DRAFT locale).
-- NON applicare automaticamente. Solo staging con autorizzazione titolare.
-- Non riscrive RLS globali. Tabelle device_login restano service_role only.
-- Fonte ruoli: school_user_roles (nessuna profiles.role).

-- ---------------------------------------------------------------------------
-- 1) Challenges: audience + admin_user_id
-- ---------------------------------------------------------------------------
ALTER TABLE public.device_login_challenges
  ADD COLUMN IF NOT EXISTS audience text NOT NULL DEFAULT 'student'
    CHECK (audience IN ('student', 'admin'));

ALTER TABLE public.device_login_challenges
  ADD COLUMN IF NOT EXISTS admin_user_id uuid
    REFERENCES auth.users (id) ON DELETE SET NULL;

COMMENT ON COLUMN public.device_login_challenges.audience IS
  'student = QR allievo; admin = QR gestionale. Create/approve/exchange gated per audience.';

COMMENT ON COLUMN public.device_login_challenges.admin_user_id IS
  'Impostato solo su approve audience=admin (JWT admin). Mai dal body client.';

CREATE INDEX IF NOT EXISTS device_login_challenges_audience_status_idx
  ON public.device_login_challenges (audience, status, expires_at);

-- XOR soft: non forzare NOT NULL su student_user_id (già nullable).
-- Enforce a livello Edge; check DB quando una delle due è valorizzata.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'device_login_challenges_audience_identity_chk'
  ) THEN
    ALTER TABLE public.device_login_challenges
      ADD CONSTRAINT device_login_challenges_audience_identity_chk
      CHECK (
        (audience = 'student'
          AND admin_user_id IS NULL)
        OR
        (audience = 'admin'
          AND student_user_id IS NULL)
      );
  END IF;
END $$;

-- ---------------------------------------------------------------------------
-- 2) PC sessions: audience + admin_user_id; student_user_id nullable
-- ---------------------------------------------------------------------------
ALTER TABLE public.device_login_pc_sessions
  ALTER COLUMN student_user_id DROP NOT NULL;

ALTER TABLE public.device_login_pc_sessions
  ADD COLUMN IF NOT EXISTS audience text NOT NULL DEFAULT 'student'
    CHECK (audience IN ('student', 'admin'));

ALTER TABLE public.device_login_pc_sessions
  ADD COLUMN IF NOT EXISTS admin_user_id uuid
    REFERENCES auth.users (id) ON DELETE CASCADE;

UPDATE public.device_login_pc_sessions
SET audience = 'student'
WHERE audience IS DISTINCT FROM 'student'
  AND student_user_id IS NOT NULL
  AND admin_user_id IS NULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'device_login_pc_sessions_audience_xor_chk'
  ) THEN
    ALTER TABLE public.device_login_pc_sessions
      ADD CONSTRAINT device_login_pc_sessions_audience_xor_chk
      CHECK (
        (audience = 'student'
          AND student_user_id IS NOT NULL
          AND admin_user_id IS NULL)
        OR
        (audience = 'admin'
          AND admin_user_id IS NOT NULL
          AND student_user_id IS NULL)
      );
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS device_login_pc_sessions_admin_idx
  ON public.device_login_pc_sessions (admin_user_id, created_at DESC)
  WHERE admin_user_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS device_login_pc_sessions_audience_auth_idx
  ON public.device_login_pc_sessions (audience, auth_session_id)
  WHERE auth_session_id IS NOT NULL;

COMMENT ON COLUMN public.device_login_pc_sessions.audience IS
  'Distingue claim Auth Hook: student→liana_pc; admin→liana_admin_pc.';

-- ---------------------------------------------------------------------------
-- 3) Audit: admin_user_id opzionale (event_type resta la chiave semantica)
-- ---------------------------------------------------------------------------
ALTER TABLE public.device_login_audit_events
  ADD COLUMN IF NOT EXISTS admin_user_id uuid;

ALTER TABLE public.device_login_audit_events
  ADD COLUMN IF NOT EXISTS audience text
    CHECK (audience IS NULL OR audience IN ('student', 'admin'));

-- ---------------------------------------------------------------------------
-- 4) Predicato accesso admin PC (fail-closed). Non riscrive RLS esistenti.
--    Usabile da Edge/future RPC; GRANT solo service_role in questa draft.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.device_login_admin_pc_session_is_active(p_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.device_login_pc_sessions s
    WHERE s.id = p_id
      AND s.audience = 'admin'
      AND s.revoked_at IS NULL
      AND s.expires_at IS NOT NULL
      AND s.idle_expires_at IS NOT NULL
      AND s.expires_at > now()
      AND s.idle_expires_at > now()
  );
$$;

REVOKE ALL ON FUNCTION public.device_login_admin_pc_session_is_active(uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.device_login_admin_pc_session_is_active(uuid)
  TO service_role;

COMMENT ON FUNCTION public.device_login_admin_pc_session_is_active(uuid) IS
  'True se sessione PC admin attiva (audience=admin, scadenze obbligatorie).';
