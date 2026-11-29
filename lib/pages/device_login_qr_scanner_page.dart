import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../theme/app_visual_tokens.dart';
import '../widgets/branded_app_bar_title.dart';

/// Scanner QR Web/PWA (Safari iOS incluso quando getUserMedia è disponibile).
/// Restituisce il payload grezzo; la pagina chiamante valida il challenge.
class DeviceLoginQrScannerPage extends StatefulWidget {
  const DeviceLoginQrScannerPage({super.key});

  @override
  State<DeviceLoginQrScannerPage> createState() =>
      _DeviceLoginQrScannerPageState();
}

class _DeviceLoginQrScannerPageState extends State<DeviceLoginQrScannerPage> {
  final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
    facing: CameraFacing.back,
    formats: const [BarcodeFormat.qrCode],
  );

  bool _handled = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim();
      if (raw == null || raw.isEmpty) continue;
      _handled = true;
      _controller.stop();
      Navigator.of(context).pop(raw);
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: AppVisual.logoBlue,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        toolbarHeight: kLianaAppBarToolbarHeight,
        titleSpacing: 8,
        title: const SectionAppBarTitle('Scansiona QR'),
        actions: const [
          LianaAppBarHomeLogoAction(),
          SizedBox(width: 4),
        ],
        shape: const RoundedRectangleBorder(),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (context, error) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted || _error != null) return;
                setState(() {
                  _error = error.errorCode == MobileScannerErrorCode.permissionDenied
                      ? 'Permesso fotocamera negato. Abilita la fotocamera nelle impostazioni e riprova.'
                      : 'Fotocamera non disponibile su questo dispositivo.';
                });
              });
              return const SizedBox.shrink();
            },
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              color: Colors.black.withValues(alpha: 0.55),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _error ??
                        'Inquadra il QR sul computer. Non contiene password né token.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, height: 1.35),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Indietro'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
