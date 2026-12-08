import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../services/device_login_admin_qr_context.dart';
import '../widgets/branded_app_bar_title.dart';

/// Scanner QR Web/PWA (Safari iOS incluso quando getUserMedia è disponibile).
/// Restituisce il payload grezzo; la pagina chiamante valida il challenge.
///
/// Su client destinazione (desktop web) non avvia la fotocamera.
///
/// iOS PWA: ferma la camera e attende il rilascio prima del pop, per evitare
/// crash/dispose race quando si apre subito un’altra schermata.
class DeviceLoginQrScannerPage extends StatefulWidget {
  const DeviceLoginQrScannerPage({
    super.key,
    this.offerScannerOverride,
  });

  /// Hook test / injection: se non null, bypassa [canOfferQrScanner].
  final bool? offerScannerOverride;

  @override
  State<DeviceLoginQrScannerPage> createState() =>
      _DeviceLoginQrScannerPageState();
}

class _DeviceLoginQrScannerPageState extends State<DeviceLoginQrScannerPage> {
  late final bool _offerScanner =
      widget.offerScannerOverride ?? canOfferQrScanner();

  late final MobileScannerController? _controller = _offerScanner
      ? MobileScannerController(
          detectionSpeed: DetectionSpeed.normal,
          facing: CameraFacing.back,
          formats: const [BarcodeFormat.qrCode],
        )
      : null;

  bool _handled = false;
  bool _closing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (!_offerScanner) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context).maybePop();
      });
    }
  }

  @override
  void dispose() {
    // stop() è best-effort; dispose del controller dopo lo stop del detect.
    final c = _controller;
    if (c != null) {
      try {
        c.dispose();
      } catch (_) {}
    }
    super.dispose();
  }

  Future<void> _closeWithResult(String raw) async {
    if (_closing) return;
    _closing = true;
    if (mounted) setState(() {});
    final nav = Navigator.of(context);
    try {
      await _controller?.stop();
    } catch (_) {}
    // Lascia rilasciare getUserMedia su Safari iOS prima del Navigator.pop.
    await Future<void>.delayed(const Duration(milliseconds: 180));
    if (!mounted) return;
    nav.pop(raw);
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled || _closing || !mounted) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim();
      if (raw == null || raw.isEmpty) continue;
      _handled = true;
      // Non usare setState qui: pop immediato dopo stop.
      _closeWithResult(raw);
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_offerScanner) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: lianaAppBar(
          context: context,
          title: 'Scansiona QR',
        ),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Lo scanner QR è disponibile sullo smartphone.',
              key: Key('scanner_desktop_blocked'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, height: 1.35),
            ),
          ),
        ),
      );
    }

    final controller = _controller!;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: lianaAppBar(
        context: context,
        title: 'Scansiona QR',
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (!_closing)
            MobileScanner(
              controller: controller,
              onDetect: _onDetect,
              errorBuilder: (context, error) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted || _error != null || _closing) return;
                  setState(() {
                    _error = error.errorCode ==
                            MobileScannerErrorCode.permissionDenied
                        ? 'Permesso fotocamera negato. Abilita la fotocamera nelle impostazioni e riprova.'
                        : 'Fotocamera non disponibile su questo dispositivo.';
                  });
                });
                return const SizedBox.shrink();
              },
            )
          else
            const ColoredBox(
              color: Colors.black,
              child: Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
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
                        (_closing
                            ? 'Chiusura fotocamera…'
                            : 'Inquadra il QR sul computer. Non contiene password né token.'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, height: 1.35),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _closing
                          ? null
                          : () async {
                              final nav = Navigator.of(context);
                              _closing = true;
                              try {
                                await controller.stop();
                              } catch (_) {}
                              if (!mounted) return;
                              nav.pop();
                            },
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
