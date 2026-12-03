import 'web_navigation_splash_guard_stub.dart'
    if (dart.library.html) 'web_navigation_splash_guard_web.dart' as impl;

/// Guard web: dopo Indietro/bfcache non ripresentare lo splash Capri.
void installWebNavigationSplashGuard() =>
    impl.installWebNavigationSplashGuard();
