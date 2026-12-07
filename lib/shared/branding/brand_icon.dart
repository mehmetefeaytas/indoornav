/// Uygulama ikonu üretici — aynı tasarımı vektörel olarak tüm ikon
/// boyutlarında rasterleştirir (iOS AppIcon + Android mipmap).
///
/// Kaynak tasarım: `assets/branding/app_icon.svg` (ölçeklenebilir belge).
/// Bu dosya, tasarımı doğrudan çizen bir CustomPainter içerir; çıktılar
/// Flutter'ın kendi rasterleştiricisiyle üretilir (harici araç gerekmez).
///
/// Çalıştırma: `flutter test test/branding/render_icon_test.dart`
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

// ---------------------------------------------------------------- tasarım

class _BrandIconPainter extends CustomPainter {
  const _BrandIconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 1024.0;
    canvas.save();
    canvas.scale(s, s);

    const full = Rect.fromLTWH(0, 0, 1024, 1024);

    // 1) arka plan gradyanı
    canvas.drawRect(
      full,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF062A6B), Color(0xFF0B5FFF), Color(0xFF003FB4)],
          stops: [0.0, 0.55, 1.0],
        ).createShader(full),
    );

    // 2) merkez parlaması
    canvas.drawRect(
      full,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(512, 430),
          640,
          [const Color(0xFF3D86FF).withValues(alpha: 0.75), const Color(0x000B5FFF)],
          [0.0, 1.0],
        ),
    );

    // 3) kat planı izi (hafif)
    final blueprint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white.withValues(alpha: 0.13);
    final grid = Path()
      ..moveTo(96, 706)
      ..lineTo(352, 706)
      ..lineTo(352, 604)
      ..lineTo(520, 604)
      ..lineTo(520, 700)
      ..lineTo(700, 700)
      ..lineTo(700, 612)
      ..lineTo(928, 612)
      ..moveTo(96, 800)
      ..lineTo(300, 800)
      ..lineTo(300, 740)
      ..lineTo(470, 740)
      ..lineTo(470, 812)
      ..lineTo(660, 812)
      ..lineTo(660, 742)
      ..lineTo(928, 742)
      ..moveTo(300, 604)
      ..lineTo(300, 470)
      ..lineTo(460, 470)
      ..moveTo(700, 612)
      ..lineTo(700, 470)
      ..lineTo(860, 470)
      ..addRRect(RRect.fromRectAndRadius(
          const Rect.fromLTWH(386, 392, 252, 104), const Radius.circular(14)))
      ..addOval(Rect.fromCircle(center: const Offset(250, 330), radius: 38))
      ..addOval(Rect.fromCircle(center: const Offset(790, 300), radius: 30))
      ..moveTo(150, 250)
      ..lineTo(232, 250)
      ..lineTo(232, 300);
    canvas.drawPath(grid, blueprint);

    // 4) konum pini (gölge + gradyan)
    final pin = Path()
      ..moveTo(512, 168)
      ..cubicTo(373.9, 168, 262, 279.9, 262, 418)
      ..cubicTo(262, 506.4, 308.6, 590.4, 358.8, 659.2)
      ..cubicTo(399.4, 714.8, 443.2, 759.5, 478.5, 790.8)
      ..cubicTo(496.1, 806.4, 512, 818.3, 525.1, 827.3)
      ..cubicTo(533.7, 833.2, 539.8, 836.9, 543.2, 838.9)
      ..cubicTo(546.6, 840.9, 552.7, 840.9, 561.3, 840.9)
      ..cubicTo(569.9, 840.9, 576, 840.9, 579.4, 838.9)
      ..cubicTo(582.8, 836.9, 588.9, 833.2, 597.5, 827.3)
      ..cubicTo(610.6, 818.3, 626.5, 806.4, 644.1, 790.8)
      ..cubicTo(679.4, 759.5, 723.2, 714.8, 763.8, 659.2)
      ..cubicTo(814, 590.4, 860.6, 506.4, 860.6, 418)
      ..cubicTo(860.6, 279.9, 748.7, 168, 610.6, 168)
      ..close();

    canvas.drawPath(
      pin.shift(const Offset(0, 18)),
      Paint()
        ..color = const Color(0x8C001845)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22),
    );
    canvas.drawPath(
      pin,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF4D9BFF), Color(0xFF0B5FFF), Color(0xFF00318F)],
          stops: [0.0, 0.45, 1.0],
        ).createShader(pin.getBounds()),
    );

    // 5) pin içi: beyaz daire + mavi "oda" planı (hedef işareti)
    canvas.drawCircle(const Offset(512, 430), 132, Paint()..color = Colors.white);
    final room = Paint()
      ..color = const Color(0xFF0B5FFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 17
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final roomPath = Path()
      ..moveTo(452, 496)
      ..lineTo(452, 398)
      ..lineTo(560, 398)
      ..lineTo(560, 470)
      ..moveTo(452, 452)
      ..lineTo(520, 452);
    canvas.drawPath(roomPath, room);
    canvas.drawCircle(const Offset(572, 496), 15, Paint()..color = const Color(0xFF0B5FFF));

    // 6) rota çizgisi
    final route = Path()
      ..moveTo(236, 812)
      ..cubicTo(352, 812, 372, 700, 470, 660)
      ..cubicTo(568, 620, 596, 560, 640, 452);
    canvas.drawPath(
      route,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 26
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..shader = const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [Color(0x8CFFFFFF), Color(0xFFFFFFFF)],
        ).createShader(const Rect.fromLTWH(200, 400, 500, 450)),
    );

    // 7) ok ucu (rota çizgisinin bittiği yerde)
    final arrow = Path()
      ..moveTo(694, 372)
      ..lineTo(588, 448)
      ..lineTo(640, 470)
      ..lineTo(660, 524)
      ..close();
    canvas.drawPath(arrow, Paint()..color = Colors.white);

    // 8) rota çizgisi ok ucunun altında kalmasın diye üstte ince vurgu
    canvas.drawPath(
      route,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.55),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BrandIconPainter old) => false;
}

// ---------------------------------------------------------------- çıktı boyutları

/// iOS AppIcon boyutları: (nokta, ölçek, dosya adı)
const _iosIcons = <(double, int, String)>[
  (20, 1, 'Icon-App-20x20@1x.png'),
  (20, 2, 'Icon-App-20x20@2x.png'),
  (20, 3, 'Icon-App-20x20@3x.png'),
  (29, 1, 'Icon-App-29x29@1x.png'),
  (29, 2, 'Icon-App-29x29@2x.png'),
  (29, 3, 'Icon-App-29x29@3x.png'),
  (40, 1, 'Icon-App-40x40@1x.png'),
  (40, 2, 'Icon-App-40x40@2x.png'),
  (40, 3, 'Icon-App-40x40@3x.png'),
  (60, 2, 'Icon-App-60x60@2x.png'),
  (60, 3, 'Icon-App-60x60@3x.png'),
  (76, 1, 'Icon-App-76x76@1x.png'),
  (76, 2, 'Icon-App-76x76@2x.png'),
  (83.5, 2, 'Icon-App-83.5x83.5@2x.png'),
  (1024, 1, 'Icon-App-1024x1024@1x.png'),
];

/// Android mipmap boyutları: (klasör, kenar piksel)
const _androidIcons = <(String, int)>[
  ('mipmap-mdpi', 48),
  ('mipmap-hdpi', 72),
  ('mipmap-xhdpi', 96),
  ('mipmap-xxhdpi', 144),
  ('mipmap-xxxhdpi', 192),
];

/// 1024×1024 logosunu istenen kenar boyutunda üretir.
Future<void> renderIcon(int px, String outPath) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const _BrandIconPainter().paint(canvas, Size(px.toDouble(), px.toDouble()));
  final picture = recorder.endRecording();
  final image = await picture.toImage(px, px);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File(outPath);
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(data!.buffer.asUint8List());
  image.dispose();
  picture.dispose();
}

/// Tüm ikon setini yazar; üretilen dosya sayısını döndürür.
Future<int> renderAllIcons({
  required String iosDir,
  required String androidResDir,
  required String masterDir,
}) async {
  var count = 0;
  for (final (pt, scale, name) in _iosIcons) {
    final px = (pt * scale).round();
    await renderIcon(math.max(px, 1), '$iosDir/$name');
    count++;
  }
  for (final (dir, px) in _androidIcons) {
    await renderIcon(px, '$androidResDir/$dir/ic_launcher.png');
    count++;
  }
  await renderIcon(1024, '$masterDir/app_icon_1024.png');
  count++;
  // Uygulama içi küçük marka işareti (bellek dostu, 3x yoğunluk)
  await renderIcon(152, '$masterDir/app_mark_152.png');
  count++;
  return count;
}
