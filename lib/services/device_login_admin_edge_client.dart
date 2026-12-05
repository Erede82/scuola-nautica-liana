import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import 'device_login_challenge.dart';

/// Client Edge Functions QR gestionale (audience=admin). Nessun service_role.
class DeviceLoginAdminEdgeClient {
  DeviceLoginAdminEdgeClient({http.Client? httpClient})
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

  Future<DeviceLoginChallenge> createChallenge({String? userAgent}) async {
    final res = await _http.post(
      _fn('device-login-admin-create'),
      headers: _anonHeaders(),
      body: jsonEncode({
        'userAgent': userAgent ??
            (kIsWeb ? 'Flutter Web Admin' : 'Flutter ${defaultTargetPlatform.name}'),
      }),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200 || body['ok'] != true) {
      throw StateError(body['error']?.toString() ?? 'admin_create_failed');
    }
    if (body['audience'] != null && body['audience'] != 'admin') {
      throw StateError('unexpected_audience');
    }
    return DeviceLoginChallenge(
      challengeId: body['challengeId'] as String,
      pcSecret: body['pcSecret'] as String,
      expiresAt: DateTime.parse(body['expiresAt'] as String),
      status: DeviceLoginChallengeStatus.pending,
    );
  }

  Future<DeviceLoginChallengePreview> inspect(String challengeId) async {
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) throw StateError('not_authenticated');
    final res = await _http.post(
      _fn('device-login-admin-approve'),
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

  Future<DeviceLoginChallengeStatus> approve(String challengeId) async {
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) throw StateError('not_authenticated');
    // Nessun role/aal2 nel body: l'Edge legge JWT + school_user_roles.
    final res = await _http.post(
      _fn('device-login-admin-approve'),
      headers: _anonHeaders(bearer: session.accessToken),
      body: jsonEncode({
        'challengeId': challengeId,
        'decision': 'approve',
      }),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200 || body['ok'] != true) {
      throw StateError(
        body['code']?.toString() ?? body['error']?.toString() ?? 'approve_failed',
      );
    }
    return _statusOf(body['status'] as String?);
  }

  Future<DeviceLoginChallengeStatus> deny(String challengeId) async {
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) throw StateError('not_authenticated');
    final res = await _http.post(
      _fn('device-login-admin-approve'),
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

  Future<DeviceLoginExchangeResult> exchange({
    required String challengeId,
    required String pcSecret,
  }) async {
    final res = await _http.post(
      _fn('device-login-admin-exchange'),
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

  Future<bool> touchPcSession(String pcSessionId) async {
    try {
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) return false;
      final res = await _http.post(
        _fn('device-login-admin-touch'),
        headers: _anonHeaders(bearer: session.accessToken),
        body: jsonEncode({'pcSessionId': pcSessionId}),
      );
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      return res.statusCode == 200 && body['ok'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isPcSessionActive(String pcSessionId) async {
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) return false;
    final res = await _http.post(
      _fn('device-login-admin-revoke'),
      headers: _anonHeaders(bearer: session.accessToken),
      body: jsonEncode({
        'action': 'status',
        'pcSessionId': pcSessionId,
      }),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return body['ok'] == true && body['active'] == true;
  }

  Future<void> revokePcSession(String pcSessionId) async {
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) throw StateError('not_authenticated');
    final res = await _http.post(
      _fn('device-login-admin-revoke'),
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
}
