import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contratto SQL locale: migrazione draft pronta, non applicata.
void main() {
  test('migrazione inbox contiene UNIQUE, RLS staff, INSERT RPC idempotente', () {
    final file = File(
      'supabase/migrations_draft/'
      '20261203150000_admin_inbox_registration_events_READY.sql',
    );
    expect(file.existsSync(), isTrue);
    final sql = file.readAsStringSync();

    expect(sql.contains('CREATE TABLE IF NOT EXISTS public.admin_inbox_events'), isTrue);
    expect(sql.contains("UNIQUE (event_type, student_id)"), isTrue);
    expect(sql.contains('registration_pending_review'), isTrue);
    expect(sql.contains('is_school_staff()'), isTrue);
    expect(sql.contains('ENABLE ROW LEVEL SECURITY'), isTrue);
    expect(sql.contains('ON CONFLICT (event_type, student_id) DO NOTHING'), isTrue);
    expect(sql.contains('CREATE OR REPLACE FUNCTION public.register_student_app_e164'), isTrue);
    expect(sql.contains('practice_dossiers'), isFalse);
    expect(sql.contains('INSERT INTO public.admin_inbox_events'), isTrue);
    expect(
      sql.contains("to_regprocedure('public.device_login_require_access()')"),
      isTrue,
    );
    expect(sql.contains('PERFORM public.device_login_require_access()'), isFalse);
    // Nessun backfill: niente INSERT…SELECT massivo da students.
    expect(
      RegExp(
        r"INSERT INTO public\.admin_inbox_events[\s\S]*SELECT[\s\S]*FROM public\.students",
        caseSensitive: false,
      ).hasMatch(sql),
      isFalse,
    );
  });

  test('l’ultima RPC in supabase/migrations non chiama il guard PC se manca', () {
    final dir = Directory('supabase/migrations');
    final files = dir
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.sql'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));

    const marker =
        'CREATE OR REPLACE FUNCTION public.register_student_app_e164(';
    String? lastBody;
    String? lastPath;
    final createsGuard = <String>[];
    for (final file in files) {
      final text = file.readAsStringSync();
      if (text.contains(
        'CREATE OR REPLACE FUNCTION public.device_login_require_access(',
      ) ||
          text.contains(
            'CREATE FUNCTION public.device_login_require_access(',
          )) {
        createsGuard.add(file.path);
      }
      final idx = text.lastIndexOf(marker);
      if (idx >= 0) {
        lastBody = text.substring(idx);
        lastPath = file.path;
      }
    }

    expect(createsGuard, isEmpty);
    expect(lastPath, endsWith(
      '20261212110000_guard_register_e164_missing_pc_session.sql',
    ));
    expect(lastBody, isNotNull);
    expect(
      lastBody!.contains(
        "to_regprocedure('public.device_login_require_access()')",
      ),
      isTrue,
    );
    expect(
      lastBody.contains('PERFORM public.device_login_require_access()'),
      isFalse,
    );
    expect(lastBody.contains('INSERT INTO public.students'), isTrue);
    expect(lastBody.contains('INSERT INTO public.admin_inbox_events'), isTrue);
    expect(
      lastBody.contains('ON CONFLICT (event_type, student_id) DO NOTHING'),
      isTrue,
    );
    expect(
      RegExp(
        r'INSERT INTO public\.admin_inbox_events[\s\S]*SELECT[\s\S]*FROM public\.students',
        caseSensitive: false,
      ).hasMatch(lastBody),
      isFalse,
    );
  });
}
