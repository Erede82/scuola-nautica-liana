import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contratto locale migration K.12B.23 (hardening registrazione app).
void main() {
  test('migration e164 required fields: anti-bypass e senza CHECK students', () {
    final file = File(
      'supabase/migrations/'
      '20261213120000_register_student_app_e164_required_fields.sql',
    );
    expect(file.existsSync(), isTrue);
    final sql = file.readAsStringSync();

    expect(sql.contains('CREATE OR REPLACE FUNCTION public.register_student_app_e164'), isTrue);
    expect(sql.contains("RAISE EXCEPTION 'invalid_name'"), isTrue);
    expect(sql.contains("RAISE EXCEPTION 'invalid_email'"), isTrue);
    expect(sql.contains("RAISE EXCEPTION 'email_mismatch'"), isTrue);
    expect(sql.contains("RAISE EXCEPTION 'invalid_phone'"), isTrue);
    expect(sql.contains("RAISE EXCEPTION 'invalid_phone_country_iso2'"), isTrue);
    expect(sql.contains("RAISE EXCEPTION 'phone_country_mismatch'"), isTrue);
    expect(sql.contains('FROM auth.users'), isTrue);
    expect(sql.contains('device_login_require_access()'), isTrue);
    expect(sql.contains('ON CONFLICT (event_type, student_id) DO NOTHING'), isTrue);
    expect(sql.contains("RAISE EXCEPTION 'deprecated_use_register_student_app_e164'"), isTrue);
    expect(
      sql.contains('REVOKE ALL ON FUNCTION public.register_student_app('),
      isTrue,
    );
    // Nessun CHECK globale su students in questa migration.
    expect(RegExp(r'ALTER TABLE public\.students[\s\S]*ADD CONSTRAINT', caseSensitive: false).hasMatch(sql), isFalse);
    expect(sql.contains('practice_dossiers'), isFalse);
  });

  test('ultima RPC e164 non dipende da device_login_require_access assente', () {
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
    expect(
      lastPath,
      endsWith(
        '20261215120000_guard_register_e164_required_fields.sql',
      ),
    );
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
    expect(lastBody.contains("RAISE EXCEPTION 'invalid_name'"), isTrue);
    expect(lastBody.contains("RAISE EXCEPTION 'email_mismatch'"), isTrue);
    expect(lastBody.contains('FROM auth.users'), isTrue);
    expect(lastBody.contains("RAISE EXCEPTION 'phone_country_mismatch'"), isTrue);
    expect(lastBody.contains('INSERT INTO public.students'), isTrue);
    expect(lastBody.contains('INSERT INTO public.admin_inbox_events'), isTrue);
    expect(
      lastBody.contains('ON CONFLICT (event_type, student_id) DO NOTHING'),
      isTrue,
    );
  });
}
