import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contratto locale sul draft che chiude il gap PostgREST di quiz_results.
void main() {
  final draft = File(
    'supabase/migrations_draft/20261127c_quiz_results_rls_device_login_DRAFT.sql',
  ).readAsStringSync();
  final rpcPatch = File(
    'supabase/migrations_draft/20261127d_fetch_practice_cycle_session_guard_DRAFT.sql',
  ).readAsStringSync();
  final superseded = File(
    'supabase/migrations_draft/20261127_device_login_session_kill_workstations_DRAFT.sql',
  ).readAsStringSync();

  test('draft c: RLS SELECT/INSERT + predicato; no UPDATE/DELETE authenticated', () {
    expect(draft.contains('NON APPLICARE'), isTrue);
    expect(draft.contains('ENABLE ROW LEVEL SECURITY'), isTrue);
    expect(draft.contains('quiz_results_student_select'), isTrue);
    expect(draft.contains('quiz_results_student_insert'), isTrue);
    expect(draft.contains('quiz_attempt_answers_student_select'), isTrue);
    expect(draft.contains('quiz_attempt_answers_student_insert'), isTrue);
    expect(draft.contains('device_login_access_allowed()'), isTrue);
    expect(draft.contains('user_id = (SELECT auth.uid())'), isTrue);
    expect(draft.contains('FOR UPDATE'), isFalse);
    expect(draft.contains('FOR DELETE'), isFalse);
    expect(
      draft.contains('GRANT SELECT, INSERT ON TABLE public.quiz_results'),
      isTrue,
    );
    expect(
      draft.contains(
        'GRANT EXECUTE ON FUNCTION public.device_login_access_allowed()',
      ),
      isTrue,
    );
  });

  test('draft d: fetch_practice_cycle_state chiama require_access', () {
    expect(rpcPatch.contains('device_login_require_access()'), isTrue);
    expect(rpcPatch.contains('fetch_practice_cycle_state'), isTrue);
    expect(rpcPatch.contains('NON APPLICARE'), isTrue);
  });

  test('fail-open draft è SUPERSEDED', () {
    expect(superseded.contains('SUPERSEDED'), isTrue);
  });

  test('school_kiosk resta OFF nei draft quiz', () {
    expect(draft.contains('school_kiosk resta OFF'), isTrue);
  });
}
