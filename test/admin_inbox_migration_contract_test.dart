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
    // Nessun backfill: niente INSERT…SELECT massivo da students.
    expect(
      RegExp(
        r"INSERT INTO public\.admin_inbox_events[\s\S]*SELECT[\s\S]*FROM public\.students",
        caseSensitive: false,
      ).hasMatch(sql),
      isFalse,
    );
  });
}
