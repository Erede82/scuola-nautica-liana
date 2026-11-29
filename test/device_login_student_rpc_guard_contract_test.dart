import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contratto locale sul pacchetto d+e (RPC studente SECURITY DEFINER).
void main() {
  final draftE = File(
    'supabase/migrations_draft/20261127e_student_rpc_session_guard_ALL_DRAFT.sql',
  ).readAsStringSync();
  final draftD = File(
    'supabase/migrations_draft/20261127d_fetch_practice_cycle_session_guard_DRAFT.sql',
  ).readAsStringSync();
  final applyOrder = File(
    'supabase/migrations_draft/device_login_staging_packet/APPLY_ORDER.md',
  ).readAsStringSync();

  const studentRpcsInE = <String>[
    'record_practice_sheet',
    'record_practice_review',
    'request_new_practice_cycle',
    'get_student_quiz_question_explanation',
    'submit_multi_topic_quiz_attempt',
    'submit_exam_quiz_attempt',
    'start_assigned_quiz_attempt',
    'get_assigned_quiz_attempt_questions',
    'save_assigned_quiz_attempt_answer',
    'submit_assigned_quiz_attempt',
    'abandon_assigned_quiz_attempt',
    'get_assigned_quiz_attempt_review',
    'register_student_app',
    'register_student_app_e164',
  ];

  test('draft e: header DRAFT + dipende da b + preflight require_access', () {
    expect(draftE.contains('DRAFT NON APPLICARE'), isTrue);
    expect(draftE.contains('device_login_require_access()'), isTrue);
    expect(
      draftE.contains(
        '20261127e richiede public.device_login_require_access() da 20261127b',
      ),
      isTrue,
    );
    expect(
      draftE.contains(
        'GRANT EXECUTE ON FUNCTION public.device_login_require_access()',
      ),
      isTrue,
    );
  });

  test('draft e: 14 RPC studente DEFINER con require_access; fetch solo in d', () {
    for (final name in studentRpcsInE) {
      expect(
        draftE.contains('CREATE OR REPLACE FUNCTION public.$name('),
        isTrue,
        reason: 'manca $name in e',
      );
    }
    expect(
      draftE.contains(
        'CREATE OR REPLACE FUNCTION public.fetch_practice_cycle_state(',
      ),
      isFalse,
      reason: 'fetch deve restare solo in d',
    );
    expect(studentRpcsInE, hasLength(14));

    final creates = RegExp(
      r'CREATE OR REPLACE FUNCTION public\.([a-z0-9_]+)\(',
    ).allMatches(draftE).map((m) => m.group(1)!).toList();
    expect(creates, unorderedEquals(studentRpcsInE));

    for (final name in studentRpcsInE) {
      final idx = draftE.indexOf('CREATE OR REPLACE FUNCTION public.$name(');
      final chunk = draftE.substring(idx, idx + 2200);
      expect(
        chunk.contains('PERFORM public.device_login_require_access();'),
        isTrue,
        reason: '$name senza require_access vicino all’entry',
      );
    }
  });

  test('draft d: fetch_practice_cycle_state unico; school_kiosk OFF in packet', () {
    expect(draftD.contains('fetch_practice_cycle_state'), isTrue);
    expect(draftD.contains('device_login_require_access()'), isTrue);
    expect(applyOrder.contains('20261127e_student_rpc_session_guard_ALL_DRAFT'), isTrue);
    expect(applyOrder.contains('school_kiosk'), isTrue);
    expect(applyOrder.contains('SUPERSEDED') || applyOrder.contains('superato'), isTrue);
  });
}
