import 'package:flutter_web_plugins/url_strategy.dart';

import '../utils/ios_pwa_safe_padding_web.dart' as padding;
import 'liana_url_strategy.dart';

/// Hash URL strategy Liana: root `/#/` + replace-only quando policy attiva.
///
/// Non introduce pushState sentinel, popstate absorber o touch listener.
class LianaHashUrlStrategy extends HashUrlStrategy {
  /// [platformLocation] utile nei test per mockare pathname/search/history.
  LianaHashUrlStrategy([super.platformLocation])
      : _platformLocation = platformLocation ?? BrowserPlatformLocation();

  final PlatformLocation _platformLocation;

  @override
  String prepareExternalUrl(String internalUrl) {
    return prepareLianaHashExternalUrl(
      internalUrl: internalUrl,
      pathname: _platformLocation.pathname,
      search: _platformLocation.search,
    );
  }

  @override
  void pushState(Object? state, String title, String url) {
    final external = prepareExternalUrl(url);
    writeLianaBrowserHistory(
      replaceOnlyActive: LianaHistoryPolicy.replaceOnlyActive,
      push: _platformLocation.pushState,
      replace: _platformLocation.replaceState,
      state: state,
      title: title,
      url: external,
    );
  }

  @override
  void replaceState(Object? state, String title, String url) {
    _platformLocation.replaceState(state, title, prepareExternalUrl(url));
  }
}

void configureLianaUrlStrategy() {
  LianaHistoryPolicy.configureEnvironment(
    isWeb: true,
    isIosStandalone: padding.iosPwaIsIosWeb() && padding.iosPwaIsStandalone(),
  );
  setUrlStrategy(LianaHashUrlStrategy());
}

void syncLianaHistoryAuthenticatedShell(bool authenticated) {
  LianaHistoryPolicy.setAuthenticatedShell(authenticated);
}
