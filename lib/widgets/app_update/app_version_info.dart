import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/app_update/app_build_info.dart';
import '../../services/pwa_runtime_diagnostics.dart';
import '../../theme/app_visual_tokens.dart';

/// Versione/build leggibile (Impostazioni backoffice).
///
/// Pressione prolungata: apre diagnostica PWA riservata al titolare
/// (nessun token/password).
class AppVersionInfo extends StatelessWidget {
  const AppVersionInfo({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final version = AppBuildInfo.displayVersion;
    final commit = AppBuildInfo.displayCommit;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: () => showPwaRuntimeDiagnosticsDialog(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'Versione $version\nBuild $commit',
          textAlign: TextAlign.center,
          style: textTheme.bodySmall?.copyWith(
            color: AppVisual.ink.withValues(alpha: 0.55),
            height: 1.35,
          ),
        ),
      ),
    );
  }
}

Future<void> showPwaRuntimeDiagnosticsDialog(BuildContext context) async {
  showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) {
      return FutureBuilder<PwaRuntimeDiagnosticsSnapshot>(
        future: collectPwaRuntimeDiagnostics(),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const AlertDialog(
              title: Text('Diagnostica PWA'),
              content: SizedBox(
                height: 72,
                child: Center(child: CircularProgressIndicator()),
              ),
            );
          }
          final data = snap.data;
          if (data == null) {
            return AlertDialog(
              title: const Text('Diagnostica PWA'),
              content: const Text('Raccolta non riuscita.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Chiudi'),
                ),
              ],
            );
          }
          final report = data.toOwnerReport();
          return AlertDialog(
            title: const Text('Diagnostica PWA'),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: SelectableText(
                  report,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: report));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Report copiato')),
                  );
                },
                child: const Text('Copia'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Chiudi'),
              ),
            ],
          );
        },
      );
    },
  );
}
