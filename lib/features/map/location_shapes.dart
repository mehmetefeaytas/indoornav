/// Mağaza/hizmet taban poligonları — `location_shapes.json` çözümleyicisi.
///
/// Kaynak: `tools/data_pipeline/export_shapes.mjs` (resmi Mallframe SVG'lerinden
/// birebir çıkarılmıştır). Bu dosya veri setinin *türetilmiş* görsel katmanıdır;
/// konum kayıtlarının kendisi (locations.json) değiştirilmez.
library;

import 'dart:convert';
import 'dart:ui';

import 'package:flutter/services.dart';

class LocationShape {
  final String locationId;
  final int floorNo;
  final String? placeId;
  final String? placeType;
  final List<Offset> points;

  const LocationShape({
    required this.locationId,
    required this.floorNo,
    this.placeId,
    this.placeType,
    required this.points,
  });

  Rect get bounds {
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    for (final p in points) {
      if (p.dx < minX) minX = p.dx;
      if (p.dy < minY) minY = p.dy;
      if (p.dx > maxX) maxX = p.dx;
      if (p.dy > maxY) maxY = p.dy;
    }
    return Rect.fromLTRB(minX, minY, maxX, maxY);
  }

  Offset get center => bounds.center;

  Path toPath() {
    final path = Path();
    if (points.isEmpty) return path;
    path.moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    path.close();
    return path;
  }
}

/// Kat bazında şekil indeksi + yükleme önbelleği.
class LocationShapes {
  final Map<String, LocationShape> byId;
  final Map<int, List<LocationShape>> byFloor;

  const LocationShapes(this.byId, this.byFloor);

  static const LocationShapes empty = LocationShapes({}, {});

  static LocationShapes fromJson(String raw) {
    final root = jsonDecode(raw);
    final list = (root is Map ? root['shapes'] : root) as List<dynamic>? ?? const [];
    final byId = <String, LocationShape>{};
    final byFloor = <int, List<LocationShape>>{};
    for (final e in list) {
      final j = e as Map<String, dynamic>;
      final pts = <Offset>[
        for (final p in (j['points'] as List? ?? const []))
          Offset(((p as List)[0] as num).toDouble(), (p[1] as num).toDouble()),
      ];
      if (pts.length < 3) continue;
      final shape = LocationShape(
        locationId: j['locationId'] as String,
        floorNo: (j['floorNo'] as num).toInt(),
        placeId: j['placeId'] as String?,
        placeType: j['placeType'] as String?,
        points: pts,
      );
      byId[shape.locationId] = shape;
      byFloor.putIfAbsent(shape.floorNo, () => []).add(shape);
    }
    return LocationShapes(byId, byFloor);
  }

  List<LocationShape> onFloor(int floorNo) => byFloor[floorNo] ?? const [];

  static const assetPath = 'assets/data/metropol_istanbul/location_shapes.json';

  static LocationShapes? _cache;

  static Future<LocationShapes> load() async {
    final cached = _cache;
    if (cached != null) return cached;
    final text = await rootBundle.loadString(assetPath);
    final data = fromJson(text);
    _cache = data;
    return data;
  }

  static void resetCacheForTests() => _cache = null;
}
