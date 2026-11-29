import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/services/device_login_challenge.dart';
import 'package:scuola_nautica_liana/services/device_login_challenge_memory.dart';

void main() {
  late DeviceLoginChallengeMemoryStore store;
  late DeviceLoginChallengeMemoryService service;

  setUp(() {
    store = DeviceLoginChallengeMemoryStore();
    service = DeviceLoginChallengeMemoryService(
      store: store,
      ttl: const Duration(seconds: 90),
    );
  });

  test('QR payload contiene solo challengeId, non il secret', () async {
    final c = await service.createChallenge();
    expect(c.qrPayload, c.challengeId);
    expect(c.qrPayload.contains(c.pcSecret), isFalse);
    expect(c.pcSecret.length, greaterThanOrEqualTo(32));
  });

  test('approve solo dall’allievo autenticato; exchange monouso', () async {
    final c = await service.createChallenge();

    final pending = await service.exchange(
      challengeId: c.challengeId,
      pcSecret: c.pcSecret,
    );
    expect(pending.status, DeviceLoginChallengeStatus.pending);
    expect(pending.session, isNull);

    await service.approve(
      challengeId: c.challengeId,
      authenticatedStudentUserId: 'student-1',
    );

    final first = await service.exchange(
      challengeId: c.challengeId,
      pcSecret: c.pcSecret,
    );
    expect(first.status, DeviceLoginChallengeStatus.consumed);
    expect(first.session?.accessToken, startsWith('mock-access-student-1-'));

    final replay = await service.exchange(
      challengeId: c.challengeId,
      pcSecret: c.pcSecret,
    );
    expect(replay.status, DeviceLoginChallengeStatus.consumed);
    expect(replay.session, isNull);
    expect(replay.error, 'consumed');
  });

  test('secret errato non ottiene sessione anche se approved', () async {
    final c = await service.createChallenge();
    await service.approve(
      challengeId: c.challengeId,
      authenticatedStudentUserId: 'student-1',
    );
    final bad = await service.exchange(
      challengeId: c.challengeId,
      pcSecret: 'wrong-secret',
    );
    expect(bad.session, isNull);
    expect(bad.error, 'invalid_secret');
  });

  test('PC diverso (secret diverso) non prende la sessione', () async {
    final a = await service.createChallenge();
    final b = await service.createChallenge();
    await service.approve(
      challengeId: a.challengeId,
      authenticatedStudentUserId: 'student-1',
    );
    final steal = await service.exchange(
      challengeId: a.challengeId,
      pcSecret: b.pcSecret,
    );
    expect(steal.session, isNull);
    expect(steal.error, 'invalid_secret');
  });

  test('deny e cancel bloccano lo scambio', () async {
    final denied = await service.createChallenge();
    await service.deny(
      challengeId: denied.challengeId,
      authenticatedStudentUserId: 'student-1',
    );
    final deniedEx = await service.exchange(
      challengeId: denied.challengeId,
      pcSecret: denied.pcSecret,
    );
    expect(deniedEx.status, DeviceLoginChallengeStatus.denied);

    final cancelled = await service.createChallenge();
    await service.cancel(
      challengeId: cancelled.challengeId,
      pcSecret: cancelled.pcSecret,
    );
    final cancelledEx = await service.exchange(
      challengeId: cancelled.challengeId,
      pcSecret: cancelled.pcSecret,
    );
    expect(cancelledEx.status, DeviceLoginChallengeStatus.cancelled);
  });

  test('challenge scaduta non si approva', () async {
    final short = DeviceLoginChallengeMemoryService(
      store: store,
      ttl: const Duration(milliseconds: 1),
    );
    final c = await short.createChallenge();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(
      () => short.approve(
        challengeId: c.challengeId,
        authenticatedStudentUserId: 'student-1',
      ),
      throwsStateError,
    );
  });

  test('doppia approvazione rifiutata', () async {
    final c = await service.createChallenge();
    await service.approve(
      challengeId: c.challengeId,
      authenticatedStudentUserId: 'student-1',
    );
    expect(
      () => service.approve(
        challengeId: c.challengeId,
        authenticatedStudentUserId: 'student-2',
      ),
      throwsStateError,
    );
  });

  test('TTL di default è 90 secondi', () async {
    final before = DateTime.now();
    final c = await service.createChallenge();
    final delta = c.expiresAt.difference(before);
    expect(delta.inSeconds, greaterThanOrEqualTo(89));
    expect(delta.inSeconds, lessThanOrEqualTo(91));
  });
}
