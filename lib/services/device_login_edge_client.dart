import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import 'device_login_challenge.dart';

/// API allievo: elenco/revoca sessioni PC QR (Edge `device-login-revoke`).
abstract class DeviceLoginPcSessionControl {
  Future<List<Map<String, dynamic>>> listPcSessions();
  Future<void> revokePcSession(String pcSessionId);
}

/// Client Edge Functions device-login (staging/dev). Nessun service_role nel client.
class DeviceLoginEdgeClient
    implements DeviceLoginChallengeService, DeviceLoginPcSessionControl {
  DeviceLoginEdgeClient({http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  final http.Client _http;

  Uri _fn(String name) {
    final base = SupabaseConfig.url.replaceAll(RegExp(r'/$'), '');
    return Uri.parse('$base/functions/v1/$name');
  }

  Map<String, String> _anonHeaders({String? bearer}) {
    final h = <String, String>{
      'Content-Type': 'application/json',
      'apikey': SupabaseConfig.anonKey,
    };
    if (bearer != null && bearer.isNotEmpty) {
      h['Authorization'] = 'Bearer $bearer';
    } else {
      h['Authorization'] = 'Bearer ${SupabaseConfig.anonKey}';
    }
    return h;
  }

  DeviceLoginChallengeStatus _statusOf(String? raw) {
    switch (raw) {
      case 'approved':
        return DeviceLoginChallengeStatus.approved;
      case 'denied':
        return DeviceLoginChallengeStatus.denied;
      case 'expired':
        return DeviceLoginChallengeStatus.expired;
      case 'consumed':
        return DeviceLoginChallengeStatus.consumed;
      case 'cancelled':
        return DeviceLoginChallengeStatus.cancelled;
      default:
        return DeviceLoginChallengeStatus.pending;
    }
  }

  @override
  Future<DeviceLoginChallenge> createChallenge({
    String? userAgent,
    String sessionMode = 'standard',
    int? kioskTtlMinutes,
    String? workstationProof,
  }) async {
    final res = await _http.post(
      _fn('device-login-create'),
      headers: _anonHeaders(),
      body: jsonEncode({
        'userAgent': userAgent ??
            (kIsWeb ? 'Flutter Web' : 'Flutter ${defaultTargetPlatform.name}'),
        'sessionMode': sessionMode,
        'kioskTtlMinutes': ?kioskTtlMinutes,
        if (workstationProof != null && workstationProof.isNotEmpty)
          'workstationProof': workstationProof,
      }),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200 || body['ok'] != true) {
      throw StateError(body['error']?.toString() ?? 'create_failed');
    }
    return DeviceLoginChallenge(
      challengeId: body['challengeId'] as String,
      pcSecret: body['pcSecret'] as String,
      expiresAt: DateTime.parse(body['expiresAt'] as String),
      status: DeviceLoginChallengeStatus.pending,
    );
  }

  @override
  Future<DeviceLoginChallengeStatus> approve({
    required String challengeId,
    required String authenticatedStudentUserId,
  }) async {
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) throw StateError('not_authenticated');
    final res = await _http.post(
      _fn('device-login-approve'),
      headers: _anonHeaders(bearer: session.accessToken),
      body: jsonEncode({
        'challengeId': challengeId,
        'decision': 'approve',
      }),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200 || body['ok'] != true) {
      throw StateError(body['error']?.toString() ?? 'approve_failed');
    }
    return _statusOf(body['status'] as String?);
  }

  @override
  Future<DeviceLoginChallengeStatus> deny({
    required String challengeId,
    required String authenticatedStudentUserId,
  }) async {
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) throw StateError('not_authenticated');
    final res = await _http.post(
      _fn('device-login-approve'),
      headers: _anonHeaders(bearer: session.accessToken),
      body: jsonEncode({
        'challengeId': challengeId,
        'decision': 'deny',
      }),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200 || body['ok'] != true) {
      throw StateError(body['error']?.toString() ?? 'deny_failed');
    }
    return _statusOf(body['status'] as String?);
  }

  @override
  Future<DeviceLoginChallengeStatus> cancel({
    required String challengeId,
    required String pcSecret,
  }) async {
    // Cancel = exchange non usato; PC può abbandonare senza API dedicata.
    return DeviceLoginChallengeStatus.cancelled;
  }

  @override
  Future<DeviceLoginChallengePreview> inspect({
    required String challengeId,
    required String authenticatedStudentUserId,
  }) async {
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) throw StateError('not_authenticated');
    final res = await _http.post(
      _fn('device-login-approve'),
      headers: _anonHeaders(bearer: session.accessToken),
      body: jsonEncode({
        'challengeId': challengeId,
        'decision': 'inspect',
      }),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode == 410 || body['status'] == 'expired') {
      return DeviceLoginChallengePreview(
        challengeId: challengeId,
        status: DeviceLoginChallengeStatus.expired,
        error: 'expired',
      );
    }
    if (res.statusCode != 200 || body['ok'] != true) {
      return DeviceLoginChallengePreview(
        challengeId: challengeId,
        status: _statusOf(body['status'] as String?),
        error: body['error']?.toString() ?? 'inspect_failed',
      );
    }
    return DeviceLoginChallengePreview(
      challengeId: challengeId,
      status: DeviceLoginChallengeStatus.pending,
      requesterLabel: body['requesterLabel'] as String?,
      sessionMode: body['sessionMode'] as String?,
      expiresAt: body['expiresAt'] != null
          ? DateTime.tryParse(body['expiresAt'] as String)
          : null,
    );
  }

  @override
  Future<DeviceLoginExchangeResult> exchange({
    required String challengeId,
    required String pcSecret,
  }) async {
    final res = await _http.post(
      _fn('device-login-exchange'),
      headers: _anonHeaders(),
      body: jsonEncode({
        'challengeId': challengeId,
        'pcSecret': pcSecret,
      }),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode == 410) {
      return const DeviceLoginExchangeResult(
        status: DeviceLoginChallengeStatus.expired,
        error: 'expired',
      );
    }
    if (body['status'] == 'pending' && body['ok'] == true) {
      return const DeviceLoginExchangeResult(
        status: DeviceLoginChallengeStatus.pending,
      );
    }
    if (body['status'] == 'denied') {
      return const DeviceLoginExchangeResult(
        status: DeviceLoginChallengeStatus.denied,
        error: 'denied',
      );
    }
    if (res.statusCode != 200 || body['ok'] != true) {
      return DeviceLoginExchangeResult(
        status: _statusOf(body['status'] as String?),
        error: body['error']?.toString() ?? 'exchange_failed',
      );
    }
    final session = body['session'] as Map<String, dynamic>?;
    if (session == null) {
      return DeviceLoginExchangeResult(
        status: _statusOf(body['status'] as String?),
        error: body['error']?.toString() ?? 'no_session',
      );
    }
    return DeviceLoginExchangeResult(
      status: DeviceLoginChallengeStatus.consumed,
      session: DeviceLoginSessionTokens(
        accessToken: session['access_token'] as String,
        refreshToken: session['refresh_token'] as String,
      ),
      pcSessionId: body['pcSessionId'] as String?,
      pcSessionExpiresAt: body['pcSessionExpiresAt'] != null
          ? DateTime.tryParse(body['pcSessionExpiresAt'] as String)
          : null,
      sessionMode: body['sessionMode'] as String?,
    );
  }

  Future<Map<String, dynamic>> peekChallenge(String challengeId) async {
    // Preview lato telefono: nessun endpoint pubblico di peek senza auth.
    // Il telefono mostra solo l'id scansionato; i dettagli arrivano post-approve.
    return {'challengeId': challengeId};
  }

  @override
  Future<List<Map<String, dynamic>>> listPcSessions() async {
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) throw StateError('not_authenticated');
    final res = await _http.post(
      _fn('device-login-revoke'),
      headers: _anonHeaders(bearer: session.accessToken),
      body: jsonEncode({'action': 'list'}),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200 || body['ok'] != true) {
      throw StateError(body['error']?.toString() ?? 'list_failed');
    }
    final raw = body['sessions'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  @override
  Future<void> revokePcSession(String pcSessionId) async {
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) throw StateError('not_authenticated');
    final res = await _http.post(
      _fn('device-login-revoke'),
      headers: _anonHeaders(bearer: session.accessToken),
      body: jsonEncode({
        'action': 'revoke',
        'pcSessionId': pcSessionId,
      }),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200 || body['ok'] != true) {
      throw StateError(body['error']?.toString() ?? 'revoke_failed');
    }
  }

  /// Poll stato sessione PC (per auto-logout postazione dopo revoke).
  Future<bool> isPcSessionActive(String pcSessionId) async {
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) return false;
    final res = await _http.post(
      _fn('device-login-revoke'),
      headers: _anonHeaders(bearer: session.accessToken),
      body: jsonEncode({
        'action': 'status',
        'pcSessionId': pcSessionId,
      }),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return body['ok'] == true && body['active'] == true;
  }

  /// Prolunga idle server-side (QR-PC; Edge draft estende a standard).
  /// Non supera [expires_at]. Fallisce fail-closed se sessione già idle/revocata.
  Future<bool> touchPcSession(String pcSessionId) async {
    try {
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) return false;
      final res = await _http.post(
        _fn('device-login-touch'),
        headers: _anonHeaders(bearer: session.accessToken),
        body: jsonEncode({'pcSessionId': pcSessionId}),
      );
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      return res.statusCode == 200 && body['ok'] == true;
    } catch (_) {
      return false;
    }
  }
}
