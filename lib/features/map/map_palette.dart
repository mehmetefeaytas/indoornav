/// Harita renk paleti: mağaza tabanları, hizmet ikonları, rota renkleri.
///
/// Renkler kategoriye göre belirlenir; aynı kategori her zaman aynı tonu alır,
/// böylece kat planı okunabilir bir "AVM haritası" görünümü kazanır.
library;

import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';

class MapPalette {
  MapPalette._();

  // ---- rota
  static const route = Color(0xFF0066F5);
  static const routeGlow = Color(0x330066F5);
  static const routeWalked = Color(0xFFB0BEC5);
  static const routeStart = Color(0xFF1B9C4B);
  static const routeEnd = Color(0xFFE53935);
  static const user = Color(0xFF1565C0);

  // ---- yapı
  static const floorBackground = Color(0xFFFFFFFF);
  static const floorSurface = Color(0xFFF2F5F9);
  static const corridor = Color(0xFFE8EEF6);
  static const wall = Color(0xFFCBD5E1);

  /// Kategori adından deterministik ama okunaklı bir ton üretir.
  static Color forCategory(String? category, PlaceType type) {
    final typeColor = _forType(type);
    if (category == null || category.isEmpty) return typeColor;
    final key = category.toLowerCase();
    for (final entry in _keywordColors) {
      if (key.contains(entry.$1)) return entry.$2;
    }
    // Bilinmeyen kategori: tür rengi (mağazalar için yumuşak mavi).
    return type == PlaceType.store ? _hashColor(category) : typeColor;
  }

  static Color _forType(PlaceType t) => switch (t) {
        PlaceType.restaurant => const Color(0xFFFFB74D),
        PlaceType.cafe => const Color(0xFFFFCC80),
        PlaceType.entertainment => const Color(0xFFF48FB1),
        PlaceType.market => const Color(0xFFAED581),
        PlaceType.restroom => const Color(0xFF4DD0E1),
        PlaceType.babyCare => const Color(0xFFCE93D8),
        PlaceType.prayerRoom => const Color(0xFF81C784),
        PlaceType.information => const Color(0xFF90CAF9),
        PlaceType.atm => const Color(0xFFBCAAA4),
        PlaceType.valet => const Color(0xFFB0BEC5),
        PlaceType.servicePoint => const Color(0xFF9FA8DA),
        PlaceType.store => const Color(0xFFBBDEFB),
      };

  static const List<(String, Color)> _keywordColors = [
    ('giyim', Color(0xFF9FA8DA)),
    ('moda', Color(0xFF9FA8DA)),
    ('ayakkabı', Color(0xFFB39DDB)),
    ('aksesuar', Color(0xFFFFE082)),
    ('takı', Color(0xFFFFE082)),
    ('saat', Color(0xFFFFE082)),
    ('kuyumcu', Color(0xFFFFE082)),
    ('kozmetik', Color(0xFFF8BBD0)),
    ('güzellik', Color(0xFFF8BBD0)),
    ('parfüm', Color(0xFFF8BBD0)),
    ('spor', Color(0xFF80CBC4)),
    ('elektronik', Color(0xFF81D4FA)),
    ('teknoloji', Color(0xFF81D4FA)),
    ('telefon', Color(0xFF81D4FA)),
    ('market', Color(0xFFAED581)),
    ('gıda', Color(0xFFC5E1A5)),
    ('cafe', Color(0xFFFFCC80)),
    ('kafe', Color(0xFFFFCC80)),
    ('restoran', Color(0xFFFFB74D)),
    ('yeme', Color(0xFFFFB74D)),
    ('fast food', Color(0xFFFFB74D)),
    ('tatlı', Color(0xFFFFCC80)),
    ('oyuncak', Color(0xFFF48FB1)),
    ('eğlence', Color(0xFFF48FB1)),
    ('sinema', Color(0xFFD1C4E9)),
    ('kitap', Color(0xFFD7CCC8)),
    ('kırtasiye', Color(0xFFD7CCC8)),
    ('ev', Color(0xFFB0BEC5)),
    ('mobilya', Color(0xFFB0BEC5)),
    ('beyaz eşya', Color(0xFFB0BEC5)),
    ('banka', Color(0xFF90A4AE)),
    ('döviz', Color(0xFF90A4AE)),
    ('eczane', Color(0xFF80CBC4)),
    ('optik', Color(0xFF80CBC4)),
    ('çiçek', Color(0xFFC5E1A5)),
    ('pet', Color(0xFFC5E1A5)),
    ('çocuk', Color(0xFFFFF59D)),
  ];

  static Color _hashColor(String s) {
    var h = 0;
    for (final c in s.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    const palette = [
      Color(0xFFBBDEFB),
      Color(0xFFC5CAE9),
      Color(0xFFB2DFDB),
      Color(0xFFD1C4E9),
      Color(0xFFFFE0B2),
      Color(0xFFF0F4C3),
      Color(0xFFB3E5FC),
      Color(0xFFD7CCC8),
    ];
    return palette[h % palette.length];
  }

  /// Harita üzerindeki hizmet işaretçisi rengi (koyu, ikon okunur).
  static Color marker(NodeType t) => switch (t) {
        NodeType.restroom => const Color(0xFF00897B),
        NodeType.babyCare => const Color(0xFF8E24AA),
        NodeType.prayerRoom => const Color(0xFF2E7D32),
        NodeType.information => const Color(0xFF1565C0),
        NodeType.atm => const Color(0xFF5D4037),
        NodeType.valet => const Color(0xFF455A64),
        NodeType.servicePoint => const Color(0xFF3949AB),
        NodeType.restaurant => const Color(0xFFEF6C00),
        NodeType.cafe => const Color(0xFFF57C00),
        NodeType.entertainment => const Color(0xFFD81B60),
        NodeType.market => const Color(0xFF558B2F),
        NodeType.elevator => const Color(0xFF37474F),
        NodeType.escalator => const Color(0xFF37474F),
        NodeType.stairs => const Color(0xFF37474F),
        _ => const Color(0xFF546E7A),
      };

  static IconData markerIcon(NodeType t) => switch (t) {
        NodeType.restroom => Icons.wc,
        NodeType.babyCare => Icons.child_care,
        NodeType.prayerRoom => Icons.mosque,
        NodeType.information => Icons.info_outline,
        NodeType.atm => Icons.local_atm,
        NodeType.valet => Icons.local_parking,
        NodeType.restaurant => Icons.restaurant,
        NodeType.cafe => Icons.local_cafe,
        NodeType.entertainment => Icons.attractions,
        NodeType.market => Icons.shopping_basket,
        NodeType.elevator => Icons.elevator,
        NodeType.escalator => Icons.stairs,
        NodeType.stairs => Icons.stairs,
        _ => Icons.place,
      };
}
