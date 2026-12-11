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

  test('profilo assente confermato: non tenere la sessione', () {
    expect(
      StudentSessionResume.shouldKeepAuthSession(
        studentProfileRestored: false,
        hasStudent: false,
        hasStaff: false,
        hasAuthUser: true,
        staffLookupFailed: false,
      ),
      isFalse,
    );
  });

  test('rete o staff non risolto: tenere la sessione', () {
    expect(
      StudentSessionResume.shouldKeepAuthSession(
        studentProfileRestored: null,
        hasStudent: false,
        hasStaff: false,
        hasAuthUser: true,
        staffLookupFailed: false,
      ),
      isTrue,
    );
    expect(
      StudentSessionResume.shouldKeepAuthSession(
        studentProfileRestored: false,
        hasStudent: false,
        hasStaff: false,
        hasAuthUser: true,
        staffLookupFailed: true,
      ),
      isTrue,
    );
  });

  test('studente, staff o ospite: tenere la sessione', () {
    expect(
      StudentSessionResume.shouldKeepAuthSession(
        studentProfileRestored: false,
        hasStudent: true,
        hasStaff: false,
        hasAuthUser: true,
        staffLookupFailed: false,
      ),
      isTrue,
    );
    expect(
      StudentSessionResume.shouldKeepAuthSession(
        studentProfileRestored: false,
        hasStudent: false,
        hasStaff: true,
        hasAuthUser: true,
        staffLookupFailed: false,
      ),
      isTrue,
    );
    expect(
      StudentSessionResume.shouldKeepAuthSession(
        studentProfileRestored: false,
        hasStudent: false,
        hasStaff: false,
        hasAuthUser: false,
        staffLookupFailed: false,
      ),
      isTrue,
    );
  });

  test('refresh rifiutato non è un errore di rete', () {
    expect(
      StudentSessionResume.refreshTokenRejected(
        Exception('Invalid Refresh Token: Already Used'),
      ),
      isTrue,
    );
    expect(
      StudentSessionResume.refreshTokenRejected(
        Exception('SocketException: Failed host lookup'),
      ),
      isFalse,
    );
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
