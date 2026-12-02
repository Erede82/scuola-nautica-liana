import 'package:flutter/material.dart';

import '../../services/device_login_pc_session_guard.dart';

/// Wrapper desktop/QR: reset idle su interazione reale (pointer only).
///
/// Nessuna barra «Sessione computer» / «Esci»: l’uscita resta nella sidebar.
/// L’avviso inattività è gestito dal guard via navigator root.
///
/// Non ascoltare il [ChangeNotifier] del guard qui: un rebuild globale
/// dell’albero MaterialApp a ogni tick degrada i tocchi su iPhone/Safari.
/// Polling / JWT refresh / autosave non passano da questo Listener.
class SchoolPcSessionChrome extends StatefulWidget {
  const SchoolPcSessionChrome({super.key, required this.child});

  final Widget child;

  @override
  State<SchoolPcSessionChrome> createState() => _SchoolPcSessionChromeState();
}

class _SchoolPcSessionChromeState extends State<SchoolPcSessionChrome> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      DeviceLoginPcSessionGuard.instance.ensureDesktopIdleIfNeeded();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => DeviceLoginPcSessionGuard.instance.noteActivity(),
      onPointerSignal: (_) => DeviceLoginPcSessionGuard.instance.noteActivity(),
      child: widget.child,
    );
  }
}
