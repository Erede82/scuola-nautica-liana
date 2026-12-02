import 'package:flutter/material.dart';

import '../../app_root_navigator.dart';
import '../../theme/app_visual_tokens.dart';

/// Avviso inattività (default: 4 min su sessione computer; logout a 5).
///
/// Usa sempre il navigator root: il chrome sessione sta *sopra* il Navigator
/// in [MaterialApp.builder], quindi un BuildContext locale non ha Navigator.
Future<bool?> showDeviceLoginInactivityDialog([BuildContext? context]) {
  final nav = appRootNavigatorKey.currentState;
  final ctx = nav?.overlay?.context ?? nav?.context ?? context;
  if (ctx == null || !ctx.mounted) {
    return Future<bool?>.value(null);
  }
  return showDialog<bool>(
    context: ctx,
    useRootNavigator: true,
    barrierDismissible: false,
    builder: (dialogCtx) {
      return AlertDialog(
        title: const Text('Stai ancora studiando?'),
        content: const Text(
          'La sessione su questo computer scadrà tra poco per inattività.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text(
              'Esci',
              style: TextStyle(color: AppVisual.ink.withValues(alpha: 0.75)),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            style: FilledButton.styleFrom(backgroundColor: AppVisual.logoBlue),
            child: const Text('Continua a studiare'),
          ),
        ],
      );
    },
  );
}
