import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:psbc_ui/psbc_ui.dart';

/// Extracts an OSCA ID from QR content (plain ID, URL or "OSCA ID: …" text).
String? extractOscaId(String raw) {
  final match = RegExp(r'[A-Za-z0-9][A-Za-z0-9-]{2,31}').allMatches(raw.toUpperCase()).map((m) => m.group(0)!).toList();
  if (match.isEmpty) return null;
  // Prefer something that looks like an OSCA ID (contains a digit and a dash).
  return match.firstWhere((m) => m.contains('-') && RegExp(r'\d').hasMatch(m),
      orElse: () => match.firstWhere((m) => RegExp(r'\d').hasMatch(m), orElse: () => match.first));
}

/// Camera screen that returns the scanned OSCA ID.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode, BarcodeFormat.code128, BarcodeFormat.code39]);
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final code in capture.barcodes) {
      final id = code.rawValue == null ? null : extractOscaId(code.rawValue!);
      if (id != null) {
        _done = true;
        Navigator.of(context).pop(id);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(context.tr('Scan OSCA ID / QR code'), style: t.titleLarge!.copyWith(color: Colors.white)),
        actions: [
          IconButton(
            tooltip: context.tr('Flashlight'),
            icon: const Icon(Icons.flashlight_on_outlined),
            onPressed: () => _controller.toggleTorch(),
          ),
        ],
      ),
      body: Stack(children: [
        MobileScanner(
          controller: _controller,
          onDetect: _onDetect,
          errorBuilder: (context, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: InfoNotice(
                large: true,
                icon: Icons.no_photography_outlined,
                title: context.tr(error.errorCode == MobileScannerErrorCode.permissionDenied
                    ? 'Camera permission is needed to scan'
                    : 'The camera could not be started'),
                message: context.tr('You can type your OSCA ID instead. Go back and enter it in the box.'),
                background: Colors.white,
              ),
            ),
          ),
        ),
        Center(
          child: Container(
            width: 260,
            height: 260,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white, width: 4),
              borderRadius: BorderRadius.circular(PsbcRadii.xl),
            ),
          ),
        ),
        Positioned(
          left: 24,
          right: 24,
          bottom: 40,
          child: Text(
            context.tr('Point the camera at the QR code on your OSCA ID card.'),
            textAlign: TextAlign.center,
            style: t.titleLarge!.copyWith(color: Colors.white),
          ),
        ),
      ]),
    );
  }
}
