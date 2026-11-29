import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../domain/device_login/school_workstation.dart';
import 'school_workstation_admin_service.dart';

/// Client Edge `school-workstation-admin`. Nessuna service_role. Fonte di verità remota.
class SchoolWorkstationEdgeClient implements SchoolWorkstationAdminService {
  SchoolWorkstationEdgeClient({http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  final http.Client _http;

  Uri get _fn {
    final base = SupabaseConfig.url.replaceAll(RegExp(r'/$'), '');
    return Uri.parse('$base/functions/v1/school-workstation-admin');
  }

  Map<String, String> _headers({required bool staff}) {
    final h = <String, String>{
      'Content-Type': 'application/json',
      'apikey': SupabaseConfig.anonKey,
    };
    if (staff) {
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) {
        throw StateError('not_authenticated');
      }
      h['Authorization'] = 'Bearer ${session.accessToken}';
    } else {
      h['Authorization'] = 'Bearer ${SupabaseConfig.anonKey}';
    }
    return h;
  }

  Future<Map<String, dynamic>> _post(
    Map<String, dynamic> body, {
    required bool staff,
  }) async {
    final res = await _http.post(
      _fn,
      headers: _headers(staff: staff),
      body: jsonEncode(body),
    );
    final decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) {
      throw StateError('invalid_response');
    }
    if (res.statusCode != 200 || decoded['ok'] != true) {
      throw StateError(decoded['error']?.toString() ?? 'request_failed');
    }
    return decoded;
  }

  @override
  Future<List<SchoolWorkstation>> listWorkstations() async {
    final body = await _post({'action': 'list'}, staff: true);
    final raw = body['workstations'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => SchoolWorkstation.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  @override
  Future<SchoolWorkstationGrantCode> createWorkstation({
    required String label,
  }) async {
    final body = await _post({
      'action': 'create',
      'label': label,
    }, staff: true);
    final grant = body['grant'] as Map<String, dynamic>?;
    if (grant == null) throw StateError('grant_missing');
    return SchoolWorkstationGrantCode(
      workstationId: grant['workstationId'] as String,
      code: grant['code'] as String,
      expiresAt: DateTime.parse(grant['expiresAt'] as String),
    );
  }

  @override
  Future<SchoolWorkstationGrantCode> issueGrant({
    required String workstationId,
  }) async {
    final body = await _post({
      'action': 'grant',
      'workstationId': workstationId,
    }, staff: true);
    final grant = body['grant'] as Map<String, dynamic>?;
    if (grant == null) throw StateError('grant_missing');
    return SchoolWorkstationGrantCode(
      workstationId: grant['workstationId'] as String,
      code: grant['code'] as String,
      expiresAt: DateTime.parse(grant['expiresAt'] as String),
    );
  }

  @override
  Future<void> revokeWorkstation({required String workstationId}) async {
    await _post({
      'action': 'revoke',
      'workstationId': workstationId,
    }, staff: true);
  }

  @override
  Future<SchoolWorkstationProof> claimWithCode({required String code}) async {
    final body = await _post({
      'action': 'claim',
      'code': code.trim().toUpperCase(),
    }, staff: false);
    return SchoolWorkstationProof(
      workstationId: body['workstationId'] as String,
      proof: body['proof'] as String,
      expiresAt: DateTime.parse(body['expiresAt'] as String),
      label: body['label'] as String?,
    );
  }
}
