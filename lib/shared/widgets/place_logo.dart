/// Yer logosu: paket içine gömülü marka logosu, yoksa kategori renkli avatar.
///
/// Logolar derleme zamanında indirilmiştir (`tools/data_pipeline/download_logos.mjs`);
/// çalışma zamanında ağ isteği yapılmaz.
library;

import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../features/map/map_palette.dart';

class LogoIndex {
  final Map<String, String> byPlaceId; // placeId → asset yolu

  const LogoIndex(this.byPlaceId);

  static const empty = LogoIndex({});

  static LogoIndex fromJson(Map<String, dynamic> root) {
    final entries = root['entries'] as Map<String, dynamic>? ?? const {};
    final out = <String, String>{};
    entries.forEach((k, v) {
      if (v is Map && v['path'] != null) out[k] = v['path'] as String;
    });
    return LogoIndex(out);
  }

  String? pathFor(String placeId) => byPlaceId[placeId];

  int get count => byPlaceId.length;
}

/// Logo + zarif yedek (kategori avatarı).
class PlaceLogo extends StatelessWidget {
  final PlaceType type;
  final String name;
  final String? logoPath;
  final double size;
  final double radius;

  const PlaceLogo({
    super.key,
    required this.type,
    required this.name,
    this.logoPath,
    this.size = 44,
    this.radius = 12,
  });

  @override
  Widget build(BuildContext context) {
    final bg = MapPalette.forCategory(null, type).withValues(alpha: 0.9);
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radius),
      ),
      alignment: Alignment.center,
      child: Icon(_iconFor(type), size: size * 0.5, color: Colors.white),
    );

    final path = logoPath;
    if (path == null) return fallback;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: const Color(0xFFEAEFF6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.all(size * 0.14),
        child: Image.asset(
          path,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          // Küçük ikonlarda decode maliyetini sınırla (bellek + hız).
          cacheWidth: (size * 3).round(),
          gaplessPlayback: true,
          errorBuilder: (context, error, stack) => fallback,
        ),
      ),
    );
  }

  static IconData _iconFor(PlaceType t) => switch (t) {
        PlaceType.restaurant => Icons.restaurant_rounded,
        PlaceType.cafe => Icons.local_cafe_rounded,
        PlaceType.entertainment => Icons.attractions_rounded,
        PlaceType.market => Icons.shopping_basket_rounded,
        PlaceType.restroom => Icons.wc_rounded,
        PlaceType.babyCare => Icons.child_care_rounded,
        PlaceType.prayerRoom => Icons.mosque_rounded,
        PlaceType.information => Icons.info_outline_rounded,
        PlaceType.atm => Icons.local_atm_rounded,
        PlaceType.valet => Icons.local_parking_rounded,
        PlaceType.servicePoint => Icons.miscellaneous_services_rounded,
        PlaceType.store => Icons.storefront_rounded,
      };
}

/// Küçük kategori rozeti (kategori adı → renk + ikon).
class CategoryBadge extends StatelessWidget {
  final String label;
  final PlaceType type;
  const CategoryBadge({super.key, required this.label, this.type = PlaceType.store});

  @override
  Widget build(BuildContext context) {
    final color = MapPalette.forCategory(label, type);
    final dark = _darken(color);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: dark),
      ),
    );
  }

  static Color _darken(Color c) {
    final h = HSLColor.fromColor(c);
    return h.withLightness((h.lightness * 0.42).clamp(0.0, 1.0)).toColor();
  }
}
