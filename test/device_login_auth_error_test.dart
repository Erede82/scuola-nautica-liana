import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/services/device_login_auth_error.dart';

void main() {
  test('refresh token revocato / Hook deny → revokedOrDenied (fail-closed)', () {
    expect(
      classifyDeviceLoginAuthError('AuthApiException(message: device_login_session_denied, statusCode: 403)'),
      DeviceLoginAuthFailureKind.revokedOrDenied,
    );
    expect(
      classifyDeviceLoginAuthError('Exception: invalid refresh token'),
      DeviceLoginAuthFailureKind.revokedOrDenied,
    );
    expect(
      classifyDeviceLoginAuthError('AuthException(statusCode: 500, Internal Server Error)'),
      DeviceLoginAuthFailureKind.revokedOrDenied,
    );
  });

  test('errore non classificato → transientOrUnknown ma comunque forceLogout', () {
    expect(
      classifyDeviceLoginAuthError(Exception('socket hang up')),
      DeviceLoginAuthFailureKind.transientOrUnknown,
    );
    expect(shouldForceLogoutOnAuthError(Exception('socket hang up')), isTrue);
    expect(
      shouldForceLogoutOnAuthError('status code: 500'),
      isTrue,
    );
  });
}
