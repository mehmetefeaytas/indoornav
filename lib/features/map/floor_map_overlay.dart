/// Kat planının **ekran sabit** katmanı: etiketler, işaretçiler, ölçek, kuzey.
///
/// Dünya katmanı (`FloorMapPainter`) InteractiveViewer içinde büyütülür; bu
/// katman ise dışarıdadır ve köşegen dönüşümü kendisi uygular. Böylece
/// yakınlaştırma arttığında mağaza adları ve ikonlar devleşmez, rota ile
/// üst üste binmez; her zaman okunaklı kalır.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/models/models.dart';
import '../navigation/models/route_models.dart';
import 'floor_map_painter.dart';
import 'location_shapes.dart';
import 'map_palette.dart';
import 'svg_map_data.dart';

class FloorMapOverlayPainter extends CustomPainter {
  final SvgMapData mapData;
  final int floorNo;

  /// SVG → ekran matrisi (temel yerleşim × InteractiveViewer dönüşümü).
  final Matrix4 matrix;

  final NavGraph? graph;
  final RouteResult? route;
  final GraphNode? startNode;
  final GraphNode? endNode;
  final GraphNode? userNode;
  final Offset? activePoint;
  final int? activeFloor;
  final double pulse;
  final double routeProgress;
  final LocationShapes shapes;
  final Map<String, String> locationTitles;
  final Map<String, PlaceType> locationPlaceTypes;
  final Map<String, String> locationCategories;
  final Set<String> highlightLocationIds;

  /// Haritada işaretlenecek giriş/çıkış düğümleri (aynı kattakiler çizilir).
  final List<GraphNode> entranceNodes;

  /// Navigasyonda "A" başlangıç pini çizilmez.
  final bool showStartMarker;

  final String? fontFamily;

  /// Etiket/ölçek/kuzey için güvenli alan: üst bar ve talimat kartının
  /// kapladığı bölgeye yazı basılmaz (yazı yarıda kesilmesin).
  final EdgeInsets insets;

  /// 3B perspektif eğimi (radyan). 0'dan farklıysa dikey alan sıkıştığı için
  /// etiketler aynı banda toplanıyor; çakışma eşiği büyütülür.
  final double tilt;

  FloorMapOverlayPainter({
    required this.mapData,
    required this.floorNo,
    required this.matrix,
    this.graph,
    this.route,
    this.startNode,
    this.endNode,
    this.userNode,
    this.activePoint,
    this.activeFloor,
    this.pulse = 0,
    this.routeProgress = 1,
    this.shapes = LocationShapes.empty,
    this.locationTitles = const {},
    this.locationPlaceTypes = const {},
    this.locationCategories = const {},
    this.highlightLocationIds = const {},
    this.entranceNodes = const [],
    this.showStartMarker = true,
    this.fontFamily,
    this.insets = const EdgeInsets.all(6),
    this.tilt = 0,
  });

  bool get _navigating => route != null;

  /// İşaretçilerin taşmadığı güvenli alan (paint sırasında kurulur).
  Rect _safe = Rect.zero;

  /// Ölçek çubuğu ve kuzey oku için ayrılmış bölgeler. Servis ikonları bu
  /// bölgelere düşerse çizilmez; yoksa WC ikonu ölçek plakasının üstüne
  /// biniyor ve "100 m" okunmuyordu.
  List<Rect> _chrome = const [];

  @override
  void paint(Canvas canvas, Size size) {
    final scale = FloorMapPainter.matrixScale(matrix);
    if (!scale.isFinite || scale <= 0) return;

    _safe = Rect.fromLTRB(
      insets.left,
      insets.top,
      math.max(insets.left, size.width - insets.right),
      math.max(insets.top, size.height - insets.bottom),
    );

    // Ölçek/kuzey bölgeleri işaretçilerden ÖNCE belirlenir: bir servis ikonu
    // ölçek plakasının üstüne düşerse çizilmemeli.
    final northCenter = Offset(_safe.right - 22.0, _safe.top + 20.0);
    _chrome = <Rect>[
      Rect.fromCircle(center: northCenter, radius: 17),
      Rect.fromLTWH(_safe.left - 12, _safe.bottom - 52, 150, 58),
    ];

    // Rota ekran polilinesi: etiketlerin rota üstüne binmemesi için.
    final routeScreen = _routeScreenPoints();

    final markers = <Offset>[];
    _paintVerticalMarkers(canvas, scale, markers);
    if (!_navigating) {
      _paintServiceMarkers(canvas, scale, markers);
      _paintEntrances(canvas, scale, markers);
    }

    _paintActivePoint(canvas, scale, markers);
    // Navigasyonda aktif nokta zaten "buradasın" işaretidir; başlangıç pini
    // onun üstüne binip okunmaz hâle getirmesin.
    final activeScreen = activePoint == null ? null : _screen(activePoint!);
    final startScreen = startNode == null ? null : _screen(Offset(startNode!.x, startNode!.y));
    final startCoincides = activeScreen != null &&
        startScreen != null &&
        (activeScreen - startScreen).distance < 14;
    if (showStartMarker && !startCoincides) {
      _paintPin(canvas, startNode, MapPalette.routeStart, 'A', scale, markers);
    }
    _paintPin(canvas, endNode, MapPalette.routeEnd, 'B', scale, markers);
    _paintUser(canvas, scale, markers);

    final safeRect = _safe;
    _paintLabels(canvas, size, safeRect, scale, routeScreen, markers, _chrome);
    _paintScaleBar(canvas, safeRect, scale);
    _paintNorth(canvas, northCenter);
  }

  // ------------------------------------------------------------ yardımcı

  Offset? _screen(Offset svg) {
    final p = MatrixUtils.transformPoint(matrix, svg);
    if (!p.dx.isFinite || !p.dy.isFinite) return null;
    return p;
  }

  List<Offset> _routeScreenPoints() {
    final r = route;
    final g = graph;
    if (r == null || g == null) return const [];
    final pts = <Offset>[];
    for (final p in r.polylineOnFloor(floorNo, g)) {
      final s = _screen(p);
      if (s != null) pts.add(s);
    }
    return pts;
  }

  static bool _nearPolyline(Rect rect, List<Offset> pts, double pad) {
    if (pts.length < 2) return false;
    final inflated = rect.inflate(pad);
    for (var i = 0; i + 1 < pts.length; i++) {
      if (_segmentHitsRect(pts[i], pts[i + 1], inflated)) return true;
    }
    return false;
  }

  static bool _segmentHitsRect(Offset a, Offset b, Rect r) {
    if (r.contains(a) || r.contains(b)) return true;
    return _segSeg(a, b, r.topLeft, r.topRight) ||
        _segSeg(a, b, r.topRight, r.bottomRight) ||
        _segSeg(a, b, r.bottomRight, r.bottomLeft) ||
        _segSeg(a, b, r.bottomLeft, r.topLeft);
  }

  static bool _segSeg(Offset p1, Offset p2, Offset p3, Offset p4) {
    double cross(Offset o, Offset a, Offset b) =>
        (a.dx - o.dx) * (b.dy - o.dy) - (a.dy - o.dy) * (b.dx - o.dx);
    final d1 = cross(p3, p4, p1);
    final d2 = cross(p3, p4, p2);
    final d3 = cross(p1, p2, p3);
    final d4 = cross(p1, p2, p4);
    return ((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) &&
        ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0));
  }

  // ------------------------------------------------------------ işaretçiler

  /// İşaretçiler güvenli alanın dışına taşarsa yarım ikon görünüyordu;
  /// tamamen dışarıdaysa hiç çizme.
  bool _outside(Rect safe, Offset c, double r) {
    return c.dx + r < safe.left || c.dx - r > safe.right ||
        c.dy + r < safe.top || c.dy - r > safe.bottom;
  }

  /// Ölçek çubuğu / kuzey oku bölgesine düşen işaretçi çizilmez.
  bool _onChrome(Offset c, double r) =>
      _chrome.any((z) => z.inflate(r).contains(c));

  void _paintVerticalMarkers(Canvas canvas, double scale, List<Offset> placed) {
    final g = graph;
    if (g == null) return;
    const r = 12.0;
    for (final n in g.nodesOnFloor(floorNo)) {
      if (n.nodeType != NodeType.escalator &&
          n.nodeType != NodeType.elevator &&
          n.nodeType != NodeType.stairs) {
        continue;
      }
      final c = _screen(Offset(n.x, n.y));
      if (c == null) continue;
      if (_outside(_safe, c, r + 2)) continue;
      if (_onChrome(c, r)) continue;
      if (placed.any((p) => (p - c).distance < r * 2)) continue;
      placed.add(c);

      final color = MapPalette.marker(n.nodeType);
      canvas.drawCircle(c, r, Paint()..color = Colors.white);
      canvas.drawCircle(c, r, Paint()..color = color.withValues(alpha: 0.22));
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..color = color,
      );
      final a = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(c.translate(0, -5.5), c.translate(0, 5.5), a);
      canvas.drawLine(c.translate(-3, -2.5), c.translate(0, -5.5), a);
      canvas.drawLine(c.translate(3, -2.5), c.translate(0, -5.5), a);
      canvas.drawLine(c.translate(-3, 2.5), c.translate(0, 5.5), a);
      canvas.drawLine(c.translate(3, 2.5), c.translate(0, 5.5), a);
    }
  }

  void _paintServiceMarkers(Canvas canvas, double scale, List<Offset> placed) {
    final g = graph;
    if (g == null) return;
    const r = 11.0;
    for (final n in g.nodesOnFloor(floorNo)) {
      if (!_isServiceNode(n.nodeType)) continue;
      if (highlightLocationIds.contains(n.locationId)) continue;
      final c = _screen(Offset(n.x, n.y));
      if (c == null) continue;
      if (_outside(_safe, c, r + 2)) continue;
      if (_onChrome(c, r)) continue;
      if (placed.any((p) => (p - c).distance < r * 2.1)) continue;
      placed.add(c);

      canvas.drawCircle(c, r, Paint()..color = Colors.white);
      canvas.drawCircle(c, r * 0.8, Paint()..color = MapPalette.marker(n.nodeType));
      _tinyIcon(canvas, c, MapPalette.markerIcon(n.nodeType), r * 0.92);
    }
  }

  /// Giriş/çıkış noktaları: yeşil kapı rozeti. Rota çizilirken (navigasyon)
  /// kalabalık yapmasın diye yalnızca serbest harita görünümünde çizilir.
  void _paintEntrances(Canvas canvas, double scale, List<Offset> placed) {
    if (entranceNodes.isEmpty) return;
    const r = 11.0;
    for (final n in entranceNodes) {
      if (n.floorNo != floorNo) continue;
      final c = _screen(Offset(n.x, n.y));
      if (c == null) continue;
      if (_outside(_safe, c, r + 2)) continue;
      if (_onChrome(c, r)) continue;
      if (placed.any((p) => (p - c).distance < r * 2)) continue;
      placed.add(c);

      canvas.drawCircle(c, r, Paint()..color = Colors.white);
      canvas.drawCircle(c, r * 0.84, Paint()..color = MapPalette.routeStart);
      _tinyIcon(canvas, c, Icons.door_sliding_rounded, 12);
    }
  }

  void _paintActivePoint(Canvas canvas, double scale, List<Offset> placed) {
    final p = activePoint;
    if (p == null) return;
    if (activeFloor != null && activeFloor != floorNo) return;
    final c = _screen(p);
    if (c == null) return;
    placed.add(c);

    canvas.drawCircle(
      c,
      17 * (1 + 0.55 * pulse),
      Paint()..color = MapPalette.route.withValues(alpha: 0.20 * (1 - pulse) + 0.06),
    );
    canvas.drawCircle(
      c,
      13,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = MapPalette.route,
    );
    canvas.drawCircle(c, 8.5, Paint()..color = Colors.white);
    canvas.drawCircle(c, 5.5, Paint()..color = MapPalette.route);
  }

  void _paintUser(Canvas canvas, double scale, List<Offset> placed) {
    final n = userNode;
    if (n == null || n.floorNo != floorNo) return;
    final c = _screen(Offset(n.x, n.y));
    if (c == null) return;
    placed.add(c);

    canvas.drawCircle(
      c,
      10 * (1 + 1.5 * pulse),
      Paint()..color = MapPalette.user.withValues(alpha: 0.20 * (1 - pulse)),
    );
    canvas.drawCircle(c, 10, Paint()..color = Colors.white);
    canvas.drawCircle(c, 7.2, Paint()..color = MapPalette.user);
    _tinyIcon(canvas, c, Icons.my_location, 9);
  }

  void _paintPin(
    Canvas canvas,
    GraphNode? n,
    Color color,
    String label,
    double scale,
    List<Offset> placed,
  ) {
    if (n == null || n.floorNo != floorNo) return;
    final c = _screen(Offset(n.x, n.y));
    if (c == null) return;
    placed.add(c);

    const size = 11.0;
    final base = c.translate(0, -3);
    final path = Path()
      ..moveTo(base.dx, base.dy)
      ..cubicTo(base.dx - size, base.dy - size * 1.2, base.dx - size,
          base.dy - size * 2.2, base.dx, base.dy - size * 2.2)
      ..cubicTo(base.dx + size, base.dy - size * 2.2, base.dx + size,
          base.dy - size * 1.2, base.dx, base.dy)
      ..close();
    canvas.drawPath(
      path.shift(const Offset(0, 1.5)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    canvas.drawPath(path, Paint()..color = Colors.white);
    final inner = Path()
      ..moveTo(base.dx, base.dy - size * 0.15)
      ..cubicTo(base.dx - size * 0.7, base.dy - size * 1.15, base.dx - size * 0.7,
          base.dy - size * 2.0, base.dx, base.dy - size * 2.0)
      ..cubicTo(base.dx + size * 0.7, base.dy - size * 2.0, base.dx + size * 0.7,
          base.dy - size * 1.15, base.dx, base.dy - size * 0.15)
      ..close();
    canvas.drawPath(inner, Paint()..color = color);

    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, base.translate(-tp.width / 2, -size * 1.45 - tp.height / 2));
  }

  // ------------------------------------------------------------ etiketler

  void _paintLabels(
    Canvas canvas,
    Size size,
    Rect safeRect,
    double worldScale,
    List<Offset> routeScreen,
    List<Offset> placedMarkers,
    List<Rect> reserved,
  ) {
    // Ekran uzayında çakışma denetimi: etiketler her zaman dik ve okunaklı.
    final placed = <Rect>[];
    // 3B'de dikey alan cos(tilt) kadar sıkışır: aynı sayıda etiket üst üste
    // biniyordu. Daha az etiket + daha geniş çakışma payı kullan.
    final tilted = tilt.abs() > 0.01;
    final maxLabels = _navigating ? 12 : (tilted ? 16 : (worldScale > 0.5 ? 30 : 22));
    final minGap = tilted ? 5.0 : 1.5;
    const fontSize = 10.5;

    for (final sh in shapes.onFloor(floorNo)) {
      if (placed.length >= maxLabels) break;
      final title = locationTitles[sh.locationId];
      if (title == null || title.isEmpty) continue;

      final b = sh.bounds;
      // Eşik, planın ekranda kaç piksel ettiğine göre: çok küçük dükkânlar
      // yazıyla doldurulmaz, ama okunabilecek her mağaza etiketlenir.
      if (b.width * worldScale < 34 || b.height * worldScale < 12) continue;

      final pos = _screen(sh.center);
      if (pos == null) continue;
      if (!safeRect.inflate(40).contains(pos)) continue;

      // Aktif adımın / pinlerin üstüne yazma.
      final tooClose = placedMarkers.any((m) => (m - pos).distance < 44);
      if (tooClose) continue;

      // Dükkân tabanının genişliği kadar yer var; en az 56 px ver ki
      // kelimeler ortadan kırılmasın.
      var maxWidth = math.min(math.max(b.width * worldScale * 0.95, 56.0), 116.0);
      if (maxWidth < 40) continue;

      final baseStyle = TextStyle(
        fontFamily: fontFamily,
        color: const Color(0xFF16202D),
        fontSize: fontSize,
        fontWeight: FontWeight.w700,
        height: 1.08,
      );

      TextPainter layoutAt(double width) => TextPainter(
            text: TextSpan(text: title, style: baseStyle),
            textDirection: TextDirection.ltr,
            maxLines: 2,
            ellipsis: '…',
          )..layout(maxWidth: width);

      var tp = layoutAt(maxWidth);
      // Tek kelimelik uzun adlar ("ESTEWORLD") kutunun içinde ortadan
      // kırılıyordu. Sığmıyorsa satırı bir bütün olarak biraz taşımayı
      // tercih et — okunmaz "ESTEWOR / LD" olmasındansa tam ad görünsün.
      if (title.length <= 22 && tp.width > maxWidth - 1) {
        final natural = layoutAt(200);
        if (natural.width <= 132) {
          tp = natural;
          maxWidth = natural.width;
        } else if (!title.contains(' ')) {
          continue; // gerçekten sığmıyor: hiç basma
        }
      }

      var rect = Rect.fromCenter(
        center: pos,
        width: tp.width + 10,
        height: tp.height + 5,
      );
      // Yazı kesilmesin: etiketi güvenli alanın içine çek; hiç sığmıyorsa atla.
      if (rect.width > safeRect.width || rect.height > safeRect.height) continue;
      // 3B'de kenara taşan etiket kırpılıyor gibi görünüyordu: hiç basma
      // (2B'de içeri çekmek yeterli, çünkü plan kadraja tam oturuyor).
      if (tilted &&
          (rect.left < safeRect.left ||
              rect.right > safeRect.right ||
              rect.top < safeRect.top)) {
        continue;
      }
      rect = rect.shift(Offset(
        rect.left < safeRect.left
            ? safeRect.left - rect.left
            : (rect.right > safeRect.right ? safeRect.right - rect.right : 0),
        rect.top < safeRect.top
            ? safeRect.top - rect.top
            : (rect.bottom > safeRect.bottom ? safeRect.bottom - rect.bottom : 0),
      ));

      // Rota koridorunun üstüne binen mağaza adını basma (yol tarifi
      // okunabilirliği her şeyden önemli).
      if (routeScreen.length >= 2 && _nearPolyline(rect, routeScreen, 12)) continue;

      var collides = reserved.any((r) => r.overlaps(rect.inflate(2)));
      for (final r in placed) {
        if (collides) break;
        if (r.overlaps(rect.inflate(minGap))) {
          collides = true;
          break;
        }
      }
      if (collides) continue;
      placed.add(rect);

      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(4)),
        Paint()..color = Colors.white.withValues(alpha: 0.9),
      );
      tp.paint(canvas, rect.topLeft.translate(4, 2));
    }
  }

  // ------------------------------------------------------------ ekran sabitleri

  void _paintScaleBar(Canvas canvas, Rect safeRect, double worldScale) {
    const mpu = 0.17; // birim başına metre
    // SVG birim → ekran pikseli = worldScale; metre → piksel = worldScale/mpu.
    final pxPerMeter = worldScale / mpu;
    const targetPx = 74.0;
    const nice = [2.0, 5.0, 10.0, 20.0, 50.0, 100.0, 200.0, 300.0];
    var meters = nice.last;
    for (final n in nice) {
      if (n * pxPerMeter >= targetPx) {
        meters = n;
        break;
      }
    }
    final len = meters * pxPerMeter;
    final x = safeRect.left + 8.0, y = safeRect.bottom - 6.0;
    // Okunurluk: plan üzerinde arka plansız çubuk mağaza adlarıyla karışıyor.
    final plate = RRect.fromRectAndRadius(
      Rect.fromLTWH(x - 6, y - 22, len + 12, 28),
      const Radius.circular(7),
    );
    canvas.drawRRect(plate, Paint()..color = Colors.white.withValues(alpha: 0.86));
    final paint = Paint()
      ..color = const Color(0xCC1F2937)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.square;
    canvas.drawLine(Offset(x, y), Offset(x + len, y), paint);
    canvas.drawLine(Offset(x, y - 4), Offset(x, y + 4), paint);
    canvas.drawLine(Offset(x + len, y - 4), Offset(x + len, y + 4), paint);
    final label = meters >= 1000 ? '${(meters / 1000).toStringAsFixed(0)} km' : '${meters.round()} m';
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontFamily: fontFamily,
          fontSize: 10,
          color: const Color(0xCC1F2937),
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(x, y - tp.height - 4));
  }

  void _paintNorth(Canvas canvas, Offset c) {
    const r = 13.0;
    canvas.drawCircle(c, r, Paint()..color = Colors.white.withValues(alpha: 0.92));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFFD5DDE8),
    );
    final arrow = Path()
      ..moveTo(c.dx, c.dy - 8)
      ..lineTo(c.dx - 4.5, c.dy + 5)
      ..lineTo(c.dx, c.dy + 2)
      ..lineTo(c.dx + 4.5, c.dy + 5)
      ..close();
    canvas.drawPath(arrow, Paint()..color = const Color(0xFF37474F));
    final tp = TextPainter(
      text: TextSpan(
        text: 'K',
        style: TextStyle(
          fontFamily: fontFamily,
          fontSize: 8,
          color: const Color(0xFF37474F),
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, c.translate(-tp.width / 2, 4));
  }

  void _tinyIcon(Canvas canvas, Offset center, IconData icon, double size) {
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: size,
          color: Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center.translate(-tp.width / 2, -tp.height / 2));
  }

  bool _isServiceNode(NodeType t) => switch (t) {
        NodeType.restroom ||
        NodeType.babyCare ||
        NodeType.prayerRoom ||
        NodeType.information ||
        NodeType.atm ||
        NodeType.valet ||
        NodeType.servicePoint =>
          true,
        _ => false,
      };

  @override
  bool shouldRepaint(covariant FloorMapOverlayPainter old) =>
      old.floorNo != floorNo ||
      old.matrix != matrix ||
      old.route != route ||
      old.startNode != startNode ||
      old.endNode != endNode ||
      old.userNode != userNode ||
      old.pulse != pulse ||
      old.activePoint != activePoint ||
      old.routeProgress != routeProgress ||
      old.showStartMarker != showStartMarker ||
      old.highlightLocationIds.length != highlightLocationIds.length ||
      old.shapes != shapes;
}
