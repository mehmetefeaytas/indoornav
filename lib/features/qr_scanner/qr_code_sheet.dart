/// Konum için QR kodu görüntüleme (fiziksel yerleştirme için baskıya uygun).
library;

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/constants/app_constants.dart';
import '../../core/models/models.dart';

void showQrCodeSheet(BuildContext context, {required GraphNode node}) {
  final code = QrFormat.encode(floorNo: node.floorNo, locationId: node.locationId ?? node.nodeId);
  showModalBottomSheet<void>(
    context: context,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(node.name ?? node.locationId ?? 'Konum',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('${node.nodeType.label} · ${floorName(node.floorNo)}',
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E6EC)),
              ),
              child: QrImageView(data: code, size: 200, backgroundColor: Colors.white),
            ),
            const SizedBox(height: 12),
            SelectableText(code, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
            const SizedBox(height: 8),
            const Text(
              'Bu QR kodu fiziksel noktaya yerleştirilebilir (AVM yönetim izni gereklidir).',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      ),
    ),
  );
}
