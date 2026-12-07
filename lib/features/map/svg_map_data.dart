/// Hafif SVG kat planı çözümleyici.
/// Mallframe SVG'leri yalnızca path/rect/polygon/polyline + fill/stroke
/// içerir (transform/gradient/text yok) — bu alt küme tam olarak desteklenir.
/// Harita CustomPainter ile çizilir (brief §2).
library;

import 'dart:ui' as ui;

class SvgShape {
  final ui.Path path;
  final ui.Color? fill;
  final ui.Color? stroke;
  final double strokeWidth;
  const SvgShape(this.path, this.fill, this.stroke, this.strokeWidth);
}

class SvgMapData {
  final List<SvgShape> shapes;
  final double width;
  final double height;

  /// Gerçek çizimin sınırları (SVG tuvali genelde daha büyüktür; odaklama
  /// ve başlangıç yakınlaştırması bu sınırlara göre yapılır). İlk erişimde
  /// hesaplanır ve önbelleklenir.
  ui.Rect? _contentBounds;

  ui.Rect get contentBounds => _contentBounds ??= _computeContentBounds();

  SvgMapData(this.shapes, this.width, this.height);

  ui.Rect _computeContentBounds() {
    if (shapes.isEmpty) return ui.Rect.fromLTWH(0, 0, width, height);
    var r = shapes.first.path.getBounds();
    for (final s in shapes.skip(1)) {
      r = r.expandToInclude(s.path.getBounds());
    }
    // Aşırı büyük/anlamsız sınırlara karşı güvenlik
    if (!r.isFinite || r.width <= 0 || r.height <= 0) {
      return ui.Rect.fromLTWH(0, 0, width, height);
    }
    return r.intersect(ui.Rect.fromLTWH(0, 0, width, height));
  }

  static SvgMapData parse(String svg) {
    final shapes = <SvgShape>[];
    final wMatch = RegExp(r'width="([\d.]+)px"').firstMatch(svg);
    final hMatch = RegExp(r'height="([\d.]+)px"').firstMatch(svg);
    final width = wMatch != null ? double.parse(wMatch.group(1)!) : 3500.0;
    final height = hMatch != null ? double.parse(hMatch.group(1)!) : 1500.0;

    final shapeRe = RegExp(
        r'<(path|rect|polygon|polyline)\b([^>]*?)/?>',
        multiLine: true);
    for (final m in shapeRe.allMatches(svg)) {
      final tag = m.group(1)!;
      final attrs = m.group(2)!;
      if (!attrs.contains('d=') && !attrs.contains('points=') && !attrs.contains('x=')) {
        continue;
      }
      final path = _shapeToPath(tag, attrs);
      if (path == null) continue;
      final fill = _parseColor(_attr(attrs, 'fill'));
      final stroke = _parseColor(_attr(attrs, 'stroke'));
      final sw = double.tryParse(_attr(attrs, 'stroke-width') ?? '') ?? 1.0;
      if (fill == null && stroke == null) continue;
      shapes.add(SvgShape(path, fill, stroke, sw));
    }
    return SvgMapData(shapes, width, height);
  }

  static ui.Path? _shapeToPath(String tag, String attrs) {
    switch (tag) {
      case 'rect':
        final x = double.tryParse(_attr(attrs, 'x') ?? '0') ?? 0;
        final y = double.tryParse(_attr(attrs, 'y') ?? '0') ?? 0;
        final w = double.tryParse(_attr(attrs, 'width') ?? '0') ?? 0;
        final h = double.tryParse(_attr(attrs, 'height') ?? '0') ?? 0;
        if (w <= 0 || h <= 0) return null;
        return ui.Path()..addRect(ui.Rect.fromLTWH(x, y, w, h));
      case 'polygon':
      case 'polyline':
        final pts = _parsePoints(_attr(attrs, 'points') ?? '');
        if (pts.length < 2) return null;
        final p = ui.Path()..moveTo(pts[0].$1, pts[0].$2);
        for (var i = 1; i < pts.length; i++) {
          p.lineTo(pts[i].$1, pts[i].$2);
        }
        if (tag == 'polygon') p.close();
        return p;
      case 'path':
        return _parsePathD(_attr(attrs, 'd') ?? '');
    }
    return null;
  }

  static List<(double, double)> _parsePoints(String s) {
    final nums = RegExp(r'-?(?:\d+\.?\d*|\.\d+)').allMatches(s).map((m) => double.parse(m.group(0)!)).toList();
    final out = <(double, double)>[];
    for (var i = 0; i + 1 < nums.length; i += 2) {
      out.add((nums[i], nums[i + 1]));
    }
    return out;
  }

  static ui.Path? _parsePathD(String d) {
    if (d.trim().isEmpty) return null;
    final tokens = RegExp(r'[MmLlHhVvCcSsQqTtAaZz]|-?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?')
        .allMatches(d)
        .map((m) => m.group(0)!)
        .toList();
    final path = ui.Path();
    var cx = 0.0, cy = 0.0; // geçerli nokta
    var sx = 0.0, sy = 0.0; // alt yol başlangıcı
    var px = 0.0, py = 0.0; // önceki kontrol noktası (S/T için)
    var hasPrevCtrl = false;
    String? cmd;
    var i = 0;
    var started = false;
    double num() => double.parse(tokens[i++]);

    void lineTo(double x, double y) {
      if (!started) {
        path.moveTo(x, y);
        started = true;
      } else {
        path.lineTo(x, y);
      }
      cx = x;
      cy = y;
    }

    while (i < tokens.length) {
      final t = tokens[i];
      if (RegExp(r'^[A-Za-z]$').hasMatch(t)) {
        cmd = t;
        i++;
        if (cmd == 'Z' || cmd == 'z') {
          if (started) path.close();
          cx = sx;
          cy = sy;
          hasPrevCtrl = false;
        }
        continue;
      }
      if (cmd == null) {
        i++;
        continue;
      }
      switch (cmd) {
        case 'M':
          cx = num();
          cy = num();
          path.moveTo(cx, cy);
          started = true;
          sx = cx;
          sy = cy;
          cmd = 'L';
          hasPrevCtrl = false;
        case 'm':
          cx += num();
          cy += num();
          path.moveTo(cx, cy);
          started = true;
          sx = cx;
          sy = cy;
          cmd = 'l';
          hasPrevCtrl = false;
        case 'L':
          lineTo(num(), num());
          hasPrevCtrl = false;
        case 'l':
          lineTo(cx + num(), cy + num());
          hasPrevCtrl = false;
        case 'H':
          lineTo(num(), cy);
          hasPrevCtrl = false;
        case 'h':
          lineTo(cx + num(), cy);
          hasPrevCtrl = false;
        case 'V':
          lineTo(cx, num());
          hasPrevCtrl = false;
        case 'v':
          lineTo(cx, cy + num());
          hasPrevCtrl = false;
        case 'C':
          final x1 = num(), y1 = num(), x2 = num(), y2 = num();
          cx = num();
          cy = num();
          if (!started) { path.moveTo(cx, cy); started = true; }
          path.cubicTo(x1, y1, x2, y2, cx, cy);
          px = x2;
          py = y2;
          hasPrevCtrl = true;
        case 'c':
          final x1 = cx + num(), y1 = cy + num(), x2 = cx + num(), y2 = cy + num();
          cx += num();
          cy += num();
          if (!started) { path.moveTo(cx, cy); started = true; }
          path.cubicTo(x1, y1, x2, y2, cx, cy);
          px = x2;
          py = y2;
          hasPrevCtrl = true;
        case 'S':
          final oldx = cx, oldy = cy;
          final x2 = num(), y2 = num();
          cx = num();
          cy = num();
          if (!started) { path.moveTo(oldx, oldy); started = true; }
          var rx = oldx, ry = oldy;
          if (hasPrevCtrl) {
            rx = 2 * oldx - px;
            ry = 2 * oldy - py;
          }
          path.cubicTo(rx, ry, x2, y2, cx, cy);
          px = x2;
          py = y2;
          hasPrevCtrl = true;
        case 's':
          final oldx = cx, oldy = cy;
          final x2 = cx + num(), y2 = cy + num();
          cx += num();
          cy += num();
          if (!started) { path.moveTo(oldx, oldy); started = true; }
          var rx = oldx, ry = oldy;
          if (hasPrevCtrl) {
            rx = 2 * oldx - px;
            ry = 2 * oldy - py;
          }
          path.cubicTo(rx, ry, x2, y2, cx, cy);
          px = x2;
          py = y2;
          hasPrevCtrl = true;
        case 'Q':
          final x1 = num(), y1 = num();
          cx = num();
          cy = num();
          if (!started) { path.moveTo(cx, cy); started = true; }
          path.quadraticBezierTo(x1, y1, cx, cy);
          px = x1;
          py = y1;
          hasPrevCtrl = true;
        case 'q':
          final x1 = cx + num(), y1 = cy + num();
          cx += num();
          cy += num();
          if (!started) { path.moveTo(cx, cy); started = true; }
          path.quadraticBezierTo(x1, y1, cx, cy);
          px = x1;
          py = y1;
          hasPrevCtrl = true;
        case 'T':
          final oldx = cx, oldy = cy;
          cx = num();
          cy = num();
          if (!started) { path.moveTo(oldx, oldy); started = true; }
          var qx = oldx, qy = oldy;
          if (hasPrevCtrl) {
            qx = 2 * oldx - px;
            qy = 2 * oldy - py;
          }
          path.quadraticBezierTo(qx, qy, cx, cy);
          hasPrevCtrl = false;
        case 't':
          final oldx = cx, oldy = cy;
          cx += num();
          cy += num();
          if (!started) { path.moveTo(oldx, oldy); started = true; }
          var qx = oldx, qy = oldy;
          if (hasPrevCtrl) {
            qx = 2 * oldx - px;
            qy = 2 * oldy - py;
          }
          path.quadraticBezierTo(qx, qy, cx, cy);
          hasPrevCtrl = false;
        case 'A':
        case 'a':
          // Arc: bu SVG setinde kullanılmıyor; güvenli yaklaşımla uç noktaya düz çizgi
          num();
          num();
          num();
          num();
          num();
          if (cmd == 'A') {
            cx = num();
            cy = num();
          } else {
            cx += num();
            cy += num();
          }
          lineTo(cx, cy);
          hasPrevCtrl = false;
        default:
          i++;
      }
    }
    return started ? path : null;
  }

  static String? _attr(String attrs, String name) {
    final m = RegExp('\\b$name\\s*=\\s*"([^"]*)"').firstMatch(attrs);
    return m?.group(1);
  }

  static ui.Color? _parseColor(String? s) {
    if (s == null || s.isEmpty || s == 'none') return null;
    if (s.startsWith('#')) {
      final hex = s.substring(1);
      if (hex.length == 6) {
        final v = int.tryParse(hex, radix: 16);
        if (v != null) return ui.Color(0xFF000000 | v);
      }
      if (hex.length == 3) {
        final r = int.parse(hex[0] * 2, radix: 16);
        final g = int.parse(hex[1] * 2, radix: 16);
        final b = int.parse(hex[2] * 2, radix: 16);
        return ui.Color(0xFF000000 | (r << 16) | (g << 8) | b);
      }
    }
    const named = {
      'white': 0xFFFFFFFF,
      'black': 0xFF000000,
      'red': 0xFFFF0000,
      'green': 0xFF008000,
      'blue': 0xFF0000FF,
      'gray': 0xFF808080,
      'grey': 0xFF808080,
    };
    final v = named[s.toLowerCase()];
    return v == null ? null : ui.Color(v);
  }
}
