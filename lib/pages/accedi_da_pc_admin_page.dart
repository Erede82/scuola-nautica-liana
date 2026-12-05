import 'package:flutter/material.dart';

import '../config/device_login_admin_qr_config.dart';
import '../widgets/branded_app_bar_title.dart';
import '../widgets/device_login/device_login_admin_pc_qr_panel.dart';

/// PC: QR gestionale amministratore (audience=admin). Feature flag OFF di default.
class AccediDaPcAdminPage extends StatelessWidget {
  const AccediDaPcAdminPage({super.key});

  static const Color _ivory = Color(0xFFF7F3ED);

  @override
  Widget build(BuildContext context) {
    if (!DeviceLoginAdminQrConfig.enabled) {
      return Scaffold(
        backgroundColor: _ivory,
        appBar: lianaAppBar(context: context, title: 'QR gestionale'),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'QR gestionale non attivo in questa build.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: _ivory,
      appBar: lianaAppBar(context: context, title: 'QR gestionale'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          child: DeviceLoginAdminPcQrPanel(
            onAuthenticated: () => navigateAdminPcAfterLogin(context),
          ),
        ),
      ),
    );
  }
}
