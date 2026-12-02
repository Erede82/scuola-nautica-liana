import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/services/device_login_pc_session_guard.dart';
import 'package:scuola_nautica_liana/services/student_session_resume.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    DeviceLoginPcSessionGuard.instance.disarm();
    StudentSessionResume.lastOutcome = null;
  });

  test('PC QR armata: resume personale viene saltato', () async {
    DeviceLoginPcSessionGuard.instance.arm(
      pcSessionId: 'pc-test',
      sessionMode: 'standard',
    );
    final ok = await StudentSessionResume.recoverAfterForeground();
    expect(ok, isTrue);
    expect(StudentSessionResume.lastOutcome, 'pc_session_skip');
  });

  test('senza Supabase configurato: resume no-op OK', () async {
    // Nei test VM SupabaseConfig tipicamente non è configurato.
    final ok = await StudentSessionResume.recoverAfterForeground();
    expect(ok, isTrue);
    expect(
      StudentSessionResume.lastOutcome,
      anyOf('unconfigured', 'no_auth_session', 'recovered', 'pc_session_skip'),
    );
  });
}
