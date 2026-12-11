-- K.12B.3 — revoke temporary student self-write on student_extra_purchases
--
-- Causa: policy placeholder Fase 1 in 20260505001000_management_foundation.sql
--   ("checkout UI attuale") mai rimosse dopo Stripe webhook / fulfill_extra_online_order.
-- Produzione (pklzvgp…) già senza queste policy (solo select_own + staff_all).
-- Staging (bpnwxk…) le aveva ancora → self-insert/self-update P0.
--
-- Effetto atteso:
--   - allievo/privatista: solo SELECT proprie righe
--   - staff (is_school_staff): ALL invariato (omaggi/revoke via repository)
--   - service_role / fulfill_extra_online_order: invariato (SECURITY DEFINER + grant service_role)
--
-- Non tocca: payments, record_payment, student_financial_summaries, MFA/QR.

DROP POLICY IF EXISTS student_extra_purchases_student_insert_own
  ON public.student_extra_purchases;

DROP POLICY IF EXISTS student_extra_purchases_student_update_own
  ON public.student_extra_purchases;

COMMENT ON TABLE public.student_extra_purchases IS
  'Acquisti Extra: scrittura solo staff (RLS) o service_role via fulfill_extra_online_order. '
  'Allievo: SELECT own. Self-insert/update rimossi in K.12B.3.';
