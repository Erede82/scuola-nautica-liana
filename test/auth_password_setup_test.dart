import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/config/supabase_config.dart';
import 'package:scuola_nautica_liana/services/auth_flow_state.dart';
import 'package:scuola_nautica_liana/services/auth_password_setup.dart';
import 'package:scuola_nautica_liana/services/web_startup_route_guard.dart';

void main() {
  setUp(() {
    passwordRecoveryInProgress.value = false;
  });

  tearDown(() {
    passwordRecoveryInProgress.value = false;
  });

  group('1-2 recovery request redirect', () {
    test('nautica origin → password_setup marker, no fragment', () {
      final url = buildPasswordSetupRedirectUrl(
        origin: 'https://nautica.autoscuolaliana.it',
      );
      expect(url, 'https://nautica.autoscuolaliana.it/?liana_auth=password_setup');
      expect(url.contains('#'), isFalse);
    });

    test('app origin resta compatibile (senza toccare FE vecchio)', () {
      final url = SupabaseConfig.passwordSetupRedirectUrlForOrigin(
        'https://app.autoscuolaliana.it',
      );
      expect(url, 'https://app.autoscuolaliana.it/?liana_auth=password_setup');
    });
  });

  group('3 recovery token valido', () {
    test('type=recovery + access_token non riscritto a /#/', () {
      const hash = '#access_token=abc&type=recovery&refresh_token=xyz';
      expect(
        resolvedCleanStartupLocation(hash: hash, search: '', pathname: '/'),
        isNull,
      );
      expect(hasRealAuthRecoveryPayload(hash: hash, search: ''), isTrue);
      expect(uriIndicatesPasswordSetup(hash: hash, search: ''), isTrue);
    });

    test('prime URI recovery attiva flag', () {
      primePasswordSetupFromUri(
        hash: '#access_token=tok&type=recovery&refresh_token=r',
        search: '?liana_auth=password_setup',
      );
      expect(passwordRecoveryInProgress.value, isTrue);
    });
  });

  group('4-5 token scaduto / non valido', () {
    test('marker senza payload → link incompleto', () {
      expect(
        uriHasIncompletePasswordSetupLink(
          hash: '#/',
          search: '?liana_auth=password_setup',
        ),
        isTrue,
      );
      expect(
        uriIndicatesPasswordSetup(
          hash: '#/',
          search: '?liana_auth=password_setup',
        ),
        isFalse,
      );
    });

    test('type assente e senza token → non setup', () {
      expect(
        uriIndicatesPasswordSetup(hash: '#/', search: ''),
        isFalse,
      );
    });
  });

  group('invite/signup parity', () {
    test('type=invite preservato', () {
      expect(
        authTypeRequiresPasswordSetup(
          authTypeFromHashAndSearch(
            hash: '#access_token=t&type=invite',
            search: '',
          ),
        ),
        isTrue,
      );
    });
  });
}
