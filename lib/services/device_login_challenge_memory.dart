import 'dart:math';

import 'device_login_challenge.dart';

/// Store in-memory per test locali (niente rete / produzione).
class DeviceLoginChallengeMemoryStore {
  final Map<String, _Row> _rows = {};

  void clear() => _rows.clear();

  int get length => _rows.length;
}

class DeviceLoginChallengeMemoryService implements DeviceLoginChallengeService {
  DeviceLoginChallengeMemoryService({
    DeviceLoginChallengeMemoryStore? store,
    this.ttl = const Duration(seconds: 90),
    Random? random,
  })  : _store = store ?? DeviceLoginChallengeMemoryStore(),
        _random = random ?? Random.secure();

  final DeviceLoginChallengeMemoryStore _store;
  final Duration ttl;
  final Random _random;

  /// Hash locale deterministico (solo mock/test; Edge usa SHA-256 + pepper).
  String _hash(String secret) {
    var h = 2166136261;
    final mixed = 'local-pepper:$secret';
    for (final c in mixed.codeUnits) {
      h ^= c;
      h = (h * 16777619) & 0xffffffff;
    }
    return h.toRadixString(16).padLeft(8, '0');
  }

  String _newSecret() {
    final bytes = List<int>.generate(32, (_) => _random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  String _newId() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  void _expireIfNeeded(_Row row) {
    if (row.status == DeviceLoginChallengeStatus.pending ||
        row.status == DeviceLoginChallengeStatus.approved) {
      if (row.expiresAt.isBefore(DateTime.now())) {
        row.status = DeviceLoginChallengeStatus.expired;
      }
    }
  }

  @override
  Future<DeviceLoginChallenge> createChallenge({
    String? userAgent,
    String sessionMode = 'standard',
    int? kioskTtlMinutes,
    String? workstationProof,
  }) async {
    if (sessionMode == 'school_kiosk' &&
        (workstationProof == null || workstationProof.isEmpty)) {
      throw StateError('workstationProof required for school_kiosk');
    }
    final id = _newId();
    final secret = _newSecret();
    final row = _Row(
      id: id,
      secretHash: _hash(secret),
      expiresAt: DateTime.now().add(ttl),
      status: DeviceLoginChallengeStatus.pending,
    );
    _store._rows[id] = row;
    return DeviceLoginChallenge(
      challengeId: id,
      pcSecret: secret,
      expiresAt: row.expiresAt,
      status: row.status,
    );
  }

  @override
  Future<DeviceLoginChallengeStatus> approve({
    required String challengeId,
    required String authenticatedStudentUserId,
  }) async {
    if (authenticatedStudentUserId.startsWith('pending-')) {
      throw StateError('Solo allievi con iscrizione attiva possono confermare');
    }
    if (authenticatedStudentUserId.startsWith('staff-') ||
        authenticatedStudentUserId.startsWith('admin-')) {
      throw StateError('Flusso riservato agli allievi');
    }
    final row = _store._rows[challengeId];
    if (row == null) {
      throw StateError('Challenge not found');
    }
    _expireIfNeeded(row);
    if (row.status != DeviceLoginChallengeStatus.pending) {
      throw StateError('Challenge ${row.status.name}');
    }
    row.status = DeviceLoginChallengeStatus.approved;
    row.studentUserId = authenticatedStudentUserId;
    return row.status;
  }

  @override
  Future<DeviceLoginChallengePreview> inspect({
    required String challengeId,
    required String authenticatedStudentUserId,
  }) async {
    final row = _store._rows[challengeId];
    if (row == null) {
      return DeviceLoginChallengePreview(
        challengeId: challengeId,
        status: DeviceLoginChallengeStatus.expired,
        error: 'not_found',
      );
    }
    _expireIfNeeded(row);
    return DeviceLoginChallengePreview(
      challengeId: challengeId,
      status: row.status,
      requesterLabel: 'Memory PC (test)',
      sessionMode: 'standard',
      expiresAt: row.expiresAt,
    );
  }

  @override
  Future<DeviceLoginChallengeStatus> deny({
    required String challengeId,
    required String authenticatedStudentUserId,
  }) async {
    final row = _store._rows[challengeId];
    if (row == null) throw StateError('Challenge not found');
    _expireIfNeeded(row);
    if (row.status != DeviceLoginChallengeStatus.pending) {
      throw StateError('Challenge ${row.status.name}');
    }
    row.status = DeviceLoginChallengeStatus.denied;
    return row.status;
  }

  @override
  Future<DeviceLoginChallengeStatus> cancel({
    required String challengeId,
    required String pcSecret,
  }) async {
    final row = _store._rows[challengeId];
    if (row == null) throw StateError('Challenge not found');
    if (row.secretHash != _hash(pcSecret)) {
      throw StateError('Invalid secret');
    }
    if (row.status == DeviceLoginChallengeStatus.consumed) {
      throw StateError('Challenge consumed');
    }
    row.status = DeviceLoginChallengeStatus.cancelled;
    return row.status;
  }

  @override
  Future<DeviceLoginExchangeResult> exchange({
    required String challengeId,
    required String pcSecret,
  }) async {
    final row = _store._rows[challengeId];
    if (row == null) {
      return const DeviceLoginExchangeResult(
        status: DeviceLoginChallengeStatus.expired,
        error: 'not_found',
      );
    }
    if (row.secretHash != _hash(pcSecret)) {
      return DeviceLoginExchangeResult(
        status: row.status,
        error: 'invalid_secret',
      );
    }
    _expireIfNeeded(row);
    if (row.status == DeviceLoginChallengeStatus.pending) {
      return const DeviceLoginExchangeResult(
        status: DeviceLoginChallengeStatus.pending,
      );
    }
    if (row.status == DeviceLoginChallengeStatus.approved) {
      row.status = DeviceLoginChallengeStatus.consumed;
      final student = row.studentUserId ?? 'unknown';
      return DeviceLoginExchangeResult(
        status: DeviceLoginChallengeStatus.consumed,
        session: DeviceLoginSessionTokens(
          accessToken: 'mock-access-$student-${row.id}',
          refreshToken: 'mock-refresh-$student-${row.id}',
        ),
        pcSessionId: 'mock-pc-${row.id}',
        sessionMode: 'standard',
      );
    }
    return DeviceLoginExchangeResult(status: row.status, error: row.status.name);
  }
}

class _Row {
  _Row({
    required this.id,
    required this.secretHash,
    required this.expiresAt,
    required this.status,
  });

  final String id;
  final String secretHash;
  DateTime expiresAt;
  DeviceLoginChallengeStatus status;
  String? studentUserId;
}
