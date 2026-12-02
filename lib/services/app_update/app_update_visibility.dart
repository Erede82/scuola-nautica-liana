import 'package:flutter/foundation.dart';

import 'app_update_visibility_stub.dart'
    if (dart.library.html) 'app_update_visibility_web.dart' as impl;

/// Registra listener `visibilitychange` (web) per foreground check.
/// Supporta più callback (update PWA + ripristino sessione allievo).
void installAppUpdateVisibilityListener(VoidCallback onVisible) =>
    impl.installAppUpdateVisibilityListener(onVisible);

void uninstallAppUpdateVisibilityListener([VoidCallback? onVisible]) =>
    impl.uninstallAppUpdateVisibilityListener(onVisible);
