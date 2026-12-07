/// Kat planının **dünya** katmanı: SVG kat planı, mağaza tabanları ve rota.
///
/// Etiketler / işaretçiler / ölçek bu katmanda DEĞİL, `FloorMapOverlayPainter`
/// içinde çizilir. Böylece InteractiveViewer büyütmesi yalnızca haritayı
/// etkiler; yazılar ve ikonlar ekran boyutunda sabit kalır.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/models/models.dart';
import '../navigation/models/route_models.dart';
import 'location_shapes.dart';
import 'map_palette.dart';
import 'svg_map_data.dart';

class FloorMapPainter extends CustomPainter {
  final SvgMapData mapData;
  final int floorNo;
  final NavGraph? graph;
  final RouteResult? route;

  /// "A" pini bu katta çizilecekse rota başlangıç noktası işareti tekrarlanmaz.
  final GraphNode? startNode;

  /// Navigasyonda başlangıç pini/işareti gösterilmez: "buradasın" halkası
  /// zaten konumu verir, "A" pini mağaza ikonlarının üstüne biniyordu.
  final bool showStartMarker;

  final Set<String> highlightLocationIds;
  final LocationShapes shapes;
  final Map<String, String> locationCategories;
  final Map<String, PlaceType> locationPlaceTypes;

  /// Görünümün anlık yakınlaştırma oranı (InteractiveViewer). Çizgi kalınlığı
  /// ekranda sabit görünsün diye bu orana bölünür.
  final double zoom;

  /// Kilometre taşına kadar sürüklenen rota kesimi (0..1). 1 = tümü.
  ///
  /// ÖNEMLİ: Bu oran **tüm rotanın** oranıdır, tek katın değil. Bu yüzden
  /// geçilen kesimi belirlemek için `currentPoint` kullanılır; `routeProgress`
  /// yalnızca konum bilinmediğinde yedek olarak devreye girer.
  final double routeProgress;

  /// Kullanıcının bu kattaki güncel konumu (SVG). Verilirse "geçilen" kesim
  /// buna en yakın poliline köşesinden ayrılır.
  final Offset? currentPoint;

  /// 3B perspektif açısı (radyan). 0 = düz görünüm.
  final double tilt;

  FloorMapPainter({
    required this.mapData,
    required this.floorNo,
    this.graph,
    this.route,
    this.startNode,
    this.showStartMarker = true,
    this.highlightLocationIds = const {},
    this.shapes = LocationShapes.empty,
    this.locationCategories = const {},
    this.locationPlaceTypes = const {},
    this.zoom = 1,
    this.routeProgress = 1,
    this.currentPoint,
    this.tilt = 0,
  });

  // ------------------------------------------------------------ dönüşüm

  /// SVG birimleri → çocuk (CustomPaint) koordinatları matrisi.
  ///
  /// 2B: planın tamamı kadraja sığar (fit-contain).
  /// 3B: plan çok geniş olduğu için (≈3500×900) yüksekliğe göre ölçeklenir;
  /// böylece eğik görünümde plan ince bir şerit değil, dolu bir sahne olur ve
  /// kullanıcı yatayda kaydırarak gezebilir (Google Maps 3B davranışı).
  static Matrix4 matrixFor(Size size, SvgMapData mapData, {double tilt = 0}) {
    // Yerleşimi SVG tuvaline değil, gerçek içerik sınırlarına göre yap;
    // aksi hâlde boş kenar payları yüzünden plan ekranda ince bir şerit kalır.
    final c = mapData.contentBounds;
    if (tilt == 0) {
      final scale = math.min(size.width / c.width, size.height / c.height);
      final dx = (size.width - c.width * scale) / 2 - c.left * scale;
      final dy = (size.height - c.height * scale) / 2 - c.top * scale;
      return Matrix4.identity()
        ..translateByDouble(dx, dy, 0, 1)
        ..scaleByDouble(scale, scale, 1, 1);
    }
    // Eğim yüksekliği cos(tilt) kadar sıkıştırır; telafi ederek planı
    // doldur. Ancak yüksekliğe göre ölçek, 3.7:1'lik planda genişliği
    // ekranın 5 katına taşırıp "sadece birkaç mağaza görünen" aşırı yakın
    // bir görünüm üretiyordu. Genişliği en fazla ~2.2 ekranla sınırla.
    final heightScale =
        (size.height * 0.96) / math.max(c.height * math.cos(tilt), 1);
    final widthScale = (size.width * 1.65) / math.max(c.width, 1);
    final scale = math.min(heightScale, widthScale);
    return Matrix4.identity()
      ..translateByDouble(size.width / 2, size.height / 2, 0, 1)
      ..setEntry(3, 2, 0.00055)
      ..scaleByDouble(scale, scale, 1, 1)
      ..rotateX(tilt)
      ..translateByDouble(-c.center.dx, -c.center.dy, 0, 1);
  }

  /// 2B düzlemde gerçek piksel/SVG oranı.
  ///
  /// `Matrix4.getMaxScaleOnAxis()` burada YANILTICI: z ekseni 1 kaldığı için
  /// her zaman 1.0 döner ve rota kalınlığı/etiket boyutu yanlış hesaplanır.
  static double matrixScale(Matrix4 m) {
    final sx = math.sqrt(m.storage[0] * m.storage[0] + m.storage[1] * m.storage[1]);
    final sy = math.sqrt(m.storage[4] * m.storage[4] + m.storage[5] * m.storage[5]);
    return math.max(sx, sy);
  }

  /// Ekran (çocuk) koordinatı → SVG koordinatı (dokunma eşlemesi).
  static Offset screenToSvg(Size size, SvgMapData mapData, Offset local, {double tilt = 0}) {
    final m = matrixFor(size, mapData, tilt: tilt);
    final inv = Matrix4.inverted(m);
    return MatrixUtils.transformPoint(inv, local);
  }

  // ------------------------------------------------------------ çizim

  @override
  void paint(Canvas canvas, Size size) {
    final matrix = matrixFor(size, mapData, tilt: tilt);
    // Ekranda sabit kalınlık için GERÇEK ölçek gerekir: 3B'de temel matris
    // çok daha büyük olduğu için 2B fit ölçeği kullanmak rota çizgisini
    // dev bir şeride dönüştürüyordu.
    final worldScale = matrixScale(matrix) * zoom;

    canvas.save();
    canvas.transform(matrix.storage);
    _paintMap(canvas, worldScale);
    canvas.restore();
  }

  /// [worldScale] = bir SVG biriminin ekranda kaç piksel ettiği.
  void _paintMap(Canvas canvas, double worldScale) {
    // Arka plan boyanmaz: kat planı kendi şekilleriyle çizilir, dışarısı
    // harita yüzeyi rengini alır. (Eskiden tüm SVG tuvali beyaza boyanıyordu;
    // ekranda boş beyaz kutu gibi görünüyordu.)

    // 2) kat planı şekilleri (resmi SVG)
    for (final s in mapData.shapes) {
      if (s.fill != null) {
        canvas.drawPath(s.path, Paint()..style = PaintingStyle.fill..color = s.fill!);
      }
      if (s.stroke != null) {
        canvas.drawPath(
          s.path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(s.strokeWidth, 0.5)
            ..color = s.stroke!,
        );
      }
    }

    // 3) mağaza/hizmet taban dolguları (kategori rengi)
    for (final sh in shapes.onFloor(floorNo)) {
      final type = locationPlaceTypes[sh.locationId] ?? PlaceType.store;
      final color = MapPalette.forCategory(locationCategories[sh.locationId], type);
      final highlighted = highlightLocationIds.contains(sh.locationId);
      final path = sh.toPath();
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.fill
          ..color = highlighted ? const Color(0xFFFFC107) : color.withValues(alpha: 0.62),
      );
      if (highlighted) {
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 9
            ..color = const Color(0xFFFF8F00),
        );
      }
    }

    // 4) rota
    _paintRoute(canvas, worldScale);
  }

  void _paintRoute(Canvas canvas, double worldScale) {
    final r = route;
    if (r == null) return;
    final g = graph;
    if (g == null) return;
    final pts = r.polylineOnFloor(floorNo, g);
    if (pts.length < 2) return;

    // Ekran pikseli cinsinden sabit kalınlıklar (zoom + eğim telafili).
    final px = math.max(worldScale, 0.02);
    // Navigasyonda rota kalın ve net olmalı (yol tarifi okunabilirliği).
    final casing = 12.5 / px;
    final inner = 8.5 / px;
    final halo = 19.0 / px;

    // Yürünen ve kalan kesimleri ayır.
    final split = _splitAtPoint(pts, currentPoint) ??
        _splitAt(pts, routeProgress.clamp(0.0, 1.0));
    final walked = pts.sublist(0, split + 1);
    final remaining = split + 1 < pts.length ? pts.sublist(split) : const <Offset>[];

    if (walked.length >= 2) {
      canvas.drawPath(
        _pathOf(walked),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = inner * 0.85
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          // Yürünen kısım: soluk ama net görünür (eskiden neredeyse kayboluyordu).
          ..color = const Color(0xFFB0BEC5),
      );
    }
    if (remaining.length >= 2) {
      final remPath = _pathOf(remaining);
      canvas.drawPath(
        remPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = halo
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0x330066F5),
      );
      canvas.drawPath(
        remPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = casing
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = Colors.white,
      );
      canvas.drawPath(
        remPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = inner
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = MapPalette.route,
      );
      _paintRouteArrows(canvas, remaining, inner, px);
    }

    // Başlangıç işareti yalnızca "A" pini yoksa çizilir; ikisi birlikte
    // çizilince nokta pinin altında ikinci bir yeşil leke gibi görünüyordu.
    final hasStartPin =
        !showStartMarker || (startNode != null && startNode!.floorNo == floorNo);
    if (!hasStartPin) {
      canvas.drawCircle(pts.first, inner * 0.85, Paint()..color = Colors.white);
      canvas.drawCircle(pts.first, inner * 0.6, Paint()..color = MapPalette.routeStart);
    }
  }

  /// Kullanıcı konumuna en yakın poliline köşesinin indeksi.
  ///
  /// Neden gerekli: `routeFraction` tüm rotanın oranıdır (katlar arası dikey
  /// geçişler dahil). Bunu tek katın polilinine uygulamak, geçilen yolu yanlış
  /// kesiyor; rota kullanıcının arkasına da mavi olarak uzanıyor ve "hangi
  /// yöne gideceğim" sorusu cevapsız kalıyordu.
  int? _splitAtPoint(List<Offset> pts, Offset? p) {
    if (p == null || pts.length < 2) return null;
    var best = 0;
    var bestD = double.infinity;
    for (var i = 0; i < pts.length; i++) {
      final d = (pts[i] - p).distanceSquared;
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    // Konum rotadan çok uzaksa (başka kat / veri uyuşmazlığı) yedek hesap.
    return math.sqrt(bestD) > 120 ? null : best;
  }

  /// Poliline üzerinde t oranındaki noktanın indeksi (yaklaşık).
  int _splitAt(List<Offset> pts, double t) {
    if (t >= 1) return pts.length - 1;
    var total = 0.0;
    final segs = <double>[];
    for (var i = 0; i + 1 < pts.length; i++) {
      final d = (pts[i + 1] - pts[i]).distance;
      segs.add(d);
      total += d;
    }
    if (total <= 0) return 0;
    final target = total * t;
    var acc = 0.0;
    for (var i = 0; i < segs.length; i++) {
      if (acc + segs[i] >= target) return i;
      acc += segs[i];
    }
    return pts.length - 1;
  }

  Path _pathOf(List<Offset> pts) {
    final p = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final q in pts.skip(1)) {
      p.lineTo(q.dx, q.dy);
    }
    return p;
  }

  void _paintRouteArrows(Canvas canvas, List<Offset> pts, double width, double px) {
    final arrowPaint = Paint()..color = Colors.white;
    final spacing = 110.0 / px; // ekranda ~110 px'te bir ok
    var nextAt = spacing;
    var travelled = 0.0;
    for (var i = 0; i + 1 < pts.length; i++) {
      final a = pts[i], b = pts[i + 1];
      final seg = (b - a).distance;
      if (seg < 0.5) continue;
      final dir = (b - a) / seg;
      while (travelled + seg >= nextAt) {
        final t = (nextAt - travelled) / seg;
        _arrow(canvas, a + (b - a) * t, dir, width * 1.15, arrowPaint);
        nextAt += spacing;
      }
      travelled += seg;
    }
  }

  void _arrow(Canvas canvas, Offset p, Offset dir, double size, Paint paint) {
    final perp = Offset(-dir.dy, dir.dx);
    final tip = p + dir * size;
    final base = p - dir * size * 0.55;
    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo((base + perp * size * 0.62).dx, (base + perp * size * 0.62).dy)
      ..lineTo((base - perp * size * 0.62).dx, (base - perp * size * 0.62).dy)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant FloorMapPainter old) =>
      old.floorNo != floorNo ||
      old.route != route ||
      old.currentPoint != currentPoint ||
      old.startNode != startNode ||
      old.showStartMarker != showStartMarker ||
      old.zoom != zoom ||
      old.tilt != tilt ||
      old.routeProgress != routeProgress ||
      old.highlightLocationIds.length != highlightLocationIds.length ||
      old.shapes != shapes;
}
