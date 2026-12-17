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
      expect(
        url,
        'https://nautica.autoscuolaliana.it/?liana_auth=password_setup',
      );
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
      expect(uriIndicatesPasswordSetup(hash: '#/', search: ''), isFalse);
    });
  });

  group('callback già usato non riapre il setup', () {
    test('primo code con sessione entra e va ripulito', () {
      final d = resolvePasswordSetupStartup(
        hash: '#/',
        search: '?liana_auth=password_setup&code=fresh-code',
        pendingFlag: false,
        activeFlag: false,
        previouslyHandledCode: null,
        hasSession: true,
      );
      expect(d.enterSetup, isTrue);
      expect(d.showIncomplete, isFalse);
      expect(d.stripCallbackParams, isTrue);
      expect(d.handledCode, 'fresh-code');
      expect(d.clearPendingFlag, isFalse);
      expect(d.setActiveFlag, isTrue);
    });

    test('flag pendente e code ancora in URL: non entra, pulisce', () {
      final d = resolvePasswordSetupStartup(
        hash: '#/',
        search: '?liana_auth=password_setup&code=already-used',
        pendingFlag: true,
        activeFlag: false,
        previouslyHandledCode: null,
        hasSession: true,
      );
      expect(d.enterSetup, isFalse);
      expect(d.clearPendingFlag, isTrue);
      expect(d.stripCallbackParams, isTrue);
      expect(d.showIncomplete, isFalse);
      expect(d.handledCode, 'already-used');
    });

    test('code già ricordato non è un nuovo callback', () {
      final d = resolvePasswordSetupStartup(
        hash: '#/',
        search: '?liana_auth=password_setup&code=already-used',
        pendingFlag: false,
        activeFlag: false,
        previouslyHandledCode: 'already-used',
        hasSession: true,
      );
      expect(d.enterSetup, isFalse);
      expect(d.stripCallbackParams, isTrue);
    });

    test('refresh loggato senza payload non entra e spegne il flag', () {
      final d = resolvePasswordSetupStartup(
        hash: '#/',
        search: '',
        pendingFlag: true,
        activeFlag: false,
        previouslyHandledCode: 'already-used',
        hasSession: true,
      );
      expect(d.enterSetup, isFalse);
      expect(d.clearPendingFlag, isTrue);
      expect(d.stripCallbackParams, isFalse);
      expect(d.showIncomplete, isFalse);
    });

    test(
      'marker senza token e senza sessione: link incompleto, poi pulito',
      () {
        final d = resolvePasswordSetupStartup(
          hash: '#/',
          search: '?liana_auth=password_setup',
          pendingFlag: false,
          activeFlag: false,
          previouslyHandledCode: null,
          hasSession: false,
        );
        expect(d.enterSetup, isFalse);
        expect(d.showIncomplete, isTrue);
        expect(d.stripCallbackParams, isTrue);
      },
    );

    test('code non scambiato resta in URL per un retry', () {
      final d = resolvePasswordSetupStartup(
        hash: '#/',
        search: '?liana_auth=password_setup&code=not-yet',
        pendingFlag: false,
        activeFlag: false,
        previouslyHandledCode: null,
        hasSession: false,
      );
      expect(d.enterSetup, isFalse);
      expect(d.stripCallbackParams, isFalse);
    });

    test('setup attivo senza payload: il refresh a metà resta sul form', () {
      final d = resolvePasswordSetupStartup(
        hash: '#/',
        search: '',
        pendingFlag: false,
        activeFlag: true,
        previouslyHandledCode: 'fresh-code',
        hasSession: true,
      );
      expect(d.enterSetup, isTrue);
      expect(d.setActiveFlag, isTrue);
      expect(d.clearActiveFlag, isFalse);
      expect(d.stripCallbackParams, isFalse);
    });

    test(
      'setup attivo senza sessione non riapre il form al login successivo',
      () {
        final d = resolvePasswordSetupStartup(
          hash: '#/',
          search: '',
          pendingFlag: false,
          activeFlag: true,
          previouslyHandledCode: null,
          hasSession: false,
        );
        expect(d.enterSetup, isFalse);
        expect(d.clearActiveFlag, isTrue);
      },
    );

    test('strip toglie code, marker e hash token, tiene la route', () {
      expect(
        stripAuthCallbackFromHref(
          'https://app-rc.autoscuolaliana.it/?liana_auth=password_setup&code=abc#/',
        ),
        'https://app-rc.autoscuolaliana.it/#/',
      );
      expect(
        stripAuthCallbackFromHref(
          'https://app-rc.autoscuolaliana.it/#access_token=t&type=invite&refresh_token=r',
        ),
        'https://app-rc.autoscuolaliana.it/#/',
      );
      expect(
        stripAuthCallbackFromHref(
          'https://app-rc.autoscuolaliana.it/?liana_auth=password_setup&extraCheckout=success#/login',
        ),
        'https://app-rc.autoscuolaliana.it/?extraCheckout=success#/login',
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
