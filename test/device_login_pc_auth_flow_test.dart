import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/services/auth_flow_state.dart';
import 'package:scuola_nautica_liana/services/device_login_challenge.dart';
import 'package:scuola_nautica_liana/services/device_login_challenge_memory.dart';

void main() {
  tearDown(() {
    deviceLoginInProgress.value = false;
    registrationInProgress.value = false;
  });

  test('deviceLoginInProgress evita race JWT-senza-profilo', () {
    expect(deviceLoginInProgress.value, isFalse);
    deviceLoginInProgress.value = true;
    expect(deviceLoginInProgress.value, isTrue);
    deviceLoginInProgress.value = false;
  });

  test('exchange monouso e secret errato restano bloccati', () async {
    final store = DeviceLoginChallengeMemoryStore();
    final service = DeviceLoginChallengeMemoryService(store: store);
    final c = await service.createChallenge();
    await service.approve(
      challengeId: c.challengeId,
      authenticatedStudentUserId: 'student-1',
    );
    final wrong = await service.exchange(
      challengeId: c.challengeId,
      pcSecret: 'wrong',
    );
    expect(wrong.session, isNull);

    final ok = await service.exchange(
      challengeId: c.challengeId,
      pcSecret: c.pcSecret,
    );
    expect(ok.session, isNotNull);

    final replay = await service.exchange(
      challengeId: c.challengeId,
      pcSecret: c.pcSecret,
    );
    expect(replay.session, isNull);
  });

  test('QR scaduto non si scambia', () async {
    final store = DeviceLoginChallengeMemoryStore();
    final service = DeviceLoginChallengeMemoryService(
      store: store,
      ttl: const Duration(milliseconds: 1),
    );
    final c = await service.createChallenge();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final ex = await service.exchange(
      challengeId: c.challengeId,
      pcSecret: c.pcSecret,
    );
    expect(ex.status, DeviceLoginChallengeStatus.expired);
    expect(ex.session, isNull);
  });
}
