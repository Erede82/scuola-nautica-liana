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

  test('QR payload non contiene secret né token', () async {
    final c = await service.createChallenge();
    expect(c.qrPayload, equals(c.challengeId));
    expect(c.qrPayload.contains(c.pcSecret), isFalse);
    expect(c.qrPayload.toLowerCase().contains('token'), isFalse);
  });

  test('pc_secret errato e PC diverso non ottengono sessione', () async {
    final a = await service.createChallenge();
    final b = await service.createChallenge();
    await service.approve(
      challengeId: a.challengeId,
      authenticatedStudentUserId: 'student-1',
    );
    final wrong = await service.exchange(
      challengeId: a.challengeId,
      pcSecret: 'wrong',
    );
    expect(wrong.session, isNull);
    final swap = await service.exchange(
      challengeId: a.challengeId,
      pcSecret: b.pcSecret,
    );
    expect(swap.session, isNull);
  });

  test('due PC simultanei: ciascuno scambia solo il proprio challenge', () async {
    final pc1 = await service.createChallenge();
    final pc2 = await service.createChallenge();
    await service.approve(
      challengeId: pc1.challengeId,
      authenticatedStudentUserId: 'student-1',
    );
    await service.approve(
      challengeId: pc2.challengeId,
      authenticatedStudentUserId: 'student-1',
    );
    final e1 = await service.exchange(
      challengeId: pc1.challengeId,
      pcSecret: pc1.pcSecret,
    );
    final e2 = await service.exchange(
      challengeId: pc2.challengeId,
      pcSecret: pc2.pcSecret,
    );
    expect(e1.session, isNotNull);
    expect(e2.session, isNotNull);
    expect(e1.session!.accessToken, isNot(equals(e2.session!.accessToken)));
  });

  test('doppio exchange e richieste concorrenti: una sola sessione', () async {
    final c = await service.createChallenge();
    await service.approve(
      challengeId: c.challengeId,
      authenticatedStudentUserId: 'student-1',
    );
    final results = await Future.wait([
      service.exchange(challengeId: c.challengeId, pcSecret: c.pcSecret),
      service.exchange(challengeId: c.challengeId, pcSecret: c.pcSecret),
    ]);
    final withSession = results.where((r) => r.session != null).length;
    expect(withSession, 1);
  });

  test('allievo pending e staff/admin bloccati', () async {
    final pending = await service.createChallenge();
    expect(
      () => service.approve(
        challengeId: pending.challengeId,
        authenticatedStudentUserId: 'pending-user',
      ),
      throwsStateError,
    );
    final staff = await service.createChallenge();
    expect(
      () => service.approve(
        challengeId: staff.challengeId,
        authenticatedStudentUserId: 'staff-admin',
      ),
      throwsStateError,
    );
  });

  test('conferma e annullamento', () async {
    final ok = await service.createChallenge();
    await service.approve(
      challengeId: ok.challengeId,
      authenticatedStudentUserId: 'student-1',
    );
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
    expect(deniedEx.session, isNull);
  });

  test('QR scaduto non si approva né si scambia', () async {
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
    final ex = await short.exchange(
      challengeId: c.challengeId,
      pcSecret: c.pcSecret,
    );
    expect(ex.session, isNull);
  });

  test('inspect non restituisce token', () async {
    final c = await service.createChallenge();
    final preview = await service.inspect(
      challengeId: c.challengeId,
      authenticatedStudentUserId: 'student-1',
    );
    expect(preview.challengeId, c.challengeId);
    expect(preview.requesterLabel, isNotNull);
    // Nessun campo sessione sul preview.
    expect(preview.error, isNull);
  });

  test('challenge swapping: secret del challenge B non apre A', () async {
    final victimPc = await service.createChallenge();
    final attackerPc = await service.createChallenge();
    // Vittima conferma per sbaglio challenge attacker (scenario social).
    await service.approve(
      challengeId: attackerPc.challengeId,
      authenticatedStudentUserId: 'student-victim',
    );
    // PC vittima con secret proprio non ottiene sessione sull'altro id.
    final steal = await service.exchange(
      challengeId: attackerPc.challengeId,
      pcSecret: victimPc.pcSecret,
    );
    expect(steal.session, isNull);
    // Solo attacker PC con secret corretto ottiene sessione (by design QR).
    final legit = await service.exchange(
      challengeId: attackerPc.challengeId,
      pcSecret: attackerPc.pcSecret,
    );
    expect(legit.session, isNotNull);
  });
}
