import 'package:shared_preferences/shared_preferences.dart';

import '../domain/device_login/school_workstation.dart';

/// Persistenza locale della proof postazione (browser). Non espone JWT.
/// school_kiosk OFF: lo store esiste ma AccediDaPc non lo attiva finché il flag resta false.
class SchoolWorkstationProofStore {
  SchoolWorkstationProofStore({SharedPreferences? prefs}) : _prefs = prefs;

  static const _kId = 'liana_school_ws_id';
  static const _kProof = 'liana_school_ws_proof';
  static const _kExp = 'liana_school_ws_exp';
  static const _kLabel = 'liana_school_ws_label';

  SharedPreferences? _prefs;

  Future<SharedPreferences> _p() async =>
      _prefs ??= await SharedPreferences.getInstance();

  Future<SchoolWorkstationProof?> read() async {
    final p = await _p();
    final id = p.getString(_kId);
    final proof = p.getString(_kProof);
    final expRaw = p.getString(_kExp);
    if (id == null || proof == null || expRaw == null) return null;
    final exp = DateTime.tryParse(expRaw);
    if (exp == null) return null;
    final out = SchoolWorkstationProof(
      workstationId: id,
      proof: proof,
      expiresAt: exp,
      label: p.getString(_kLabel),
    );
    if (out.isExpired) {
      await clear();
      return null;
    }
    return out;
  }

  Future<void> save(SchoolWorkstationProof proof) async {
    final p = await _p();
    await p.setString(_kId, proof.workstationId);
    await p.setString(_kProof, proof.proof);
    await p.setString(_kExp, proof.expiresAt.toUtc().toIso8601String());
    if (proof.label != null) {
      await p.setString(_kLabel, proof.label!);
    } else {
      await p.remove(_kLabel);
    }
  }

  Future<void> clear() async {
    final p = await _p();
    await p.remove(_kId);
    await p.remove(_kProof);
    await p.remove(_kExp);
    await p.remove(_kLabel);
  }
}
