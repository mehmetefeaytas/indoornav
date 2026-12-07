/// QR kod tarayıcı ekranı (brief §10): içerik ayrıştırma + yerel node eşleştirme.
/// İnternet gerektirmez — eşleştirme SQLite üzerinden yapılır.
library;

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../app_state.dart';
import '../../core/constants/app_constants.dart';

class QrScannerScreen extends StatefulWidget {
  final AppState state;
  const QrScannerScreen({super.key, required this.state});

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen> {
  bool _handled = false;
  String? _lastError;

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    final barcodes = capture.barcodes;
    if (barcodes.isEmpty) return;
    final raw = barcodes.first.rawValue;
    if (raw == null || raw.isEmpty) return;
    _handled = true;

    final decoded = QrFormat.decode(raw);
    if (decoded.locationId == null) {
      setState(() {
        _handled = false;
        _lastError = 'Geçersiz QR kodu: $raw';
      });
      return;
    }

    widget.state.setLocationFromQr(raw).then((ok) {
      if (!mounted) return;
      if (ok) {
        final node = widget.state.userNode;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'Konum belirlendi: ${node?.name ?? node?.locationId} (${floorName(node?.floorNo ?? 0)})'),
        ));
        Navigator.of(context).pop();
      } else {
        setState(() {
          _handled = false;
          _lastError = 'QR kodundaki konum veri tabanında bulunamadı: $raw';
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('QR ile Konum Bul')),
      body: Stack(
        children: [
          MobileScanner(
            onDetect: _onDetect,
          ),
          if (_lastError != null)
            Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                margin: const EdgeInsets.all(16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.shade700,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(_lastError!, style: const TextStyle(color: Colors.white)),
              ),
            ),
          Align(
            alignment: Alignment.topCenter,
            child: Container(
              margin: const EdgeInsets.all(16),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'AVM içindeki INDOORNAV QR kodunu okutun.\n'
                'Format: INDOORNAV:METROPOL:FLOOR_X:KONUM_ID',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
