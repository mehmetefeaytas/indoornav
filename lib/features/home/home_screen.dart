/// Ana ekran: başlangıç/hedef seçimi, arama, kategori kısayolları,
/// hızlı erişim, harita/QR ve navigasyon tercihleri.
library;

import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../core/constants/app_constants.dart';
import '../../shared/theme/app_theme.dart';
import '../../shared/widgets/pill_chip.dart';
import '../../shared/widgets/place_logo.dart';
import '../map/map_palette.dart';
import '../map/map_screen.dart';
import '../navigation/navigation_screen.dart';
import 'endpoint_picker.dart';
import '../qr_scanner/qr_scanner_screen.dart';
import '../search/search_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    if (!state.ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (state.loadError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Veri yüklenemedi: ${state.loadError}', textAlign: TextAlign.center),
          ),
        ),
      );
    }

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _Header(state: state)),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                _RouteCard(state: state),
                const SizedBox(height: 20),
                _QuickServices(state: state),
                const SizedBox(height: 18),
                SectionHeader(title: 'Giriş / Çıkış'),
                const SizedBox(height: 8),
                EntranceChipStrip(
                  state: state,
                  onTap: (e) => showEntranceActions(context, state, e),
                ),
                const SizedBox(height: 18),
                SectionHeader(
                  title: 'Kategoriler',
                  actionLabel: 'Tümü',
                  onAction: () => _openSearch(context, state, mode: SearchMode.browse),
                ),
                // Başlık satırı zaten 24 px; araya ekstra boşluk koymuyoruz.
                _CategoryGrid(state: state),
                const SizedBox(height: 20),
                _NearbyHint(state: state),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  static void _openSearch(
    BuildContext context,
    AppState state, {
    SearchMode mode = SearchMode.destination,
    String? category,
    PlaceType? type,
  }) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SearchScreen(state: state, mode: mode, initialCategory: category, initialType: type),
    ));
  }
}

// ---------------------------------------------------------------- başlık

class _Header extends StatelessWidget {
  final AppState state;
  const _Header({required this.state});

  @override
  Widget build(BuildContext context) {
    final b = state.building;
    final top = MediaQuery.of(context).padding.top;
    return Container(
      decoration: const BoxDecoration(gradient: AppTheme.headerGradient),
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, top + 14, 18, 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.asset(
                    'assets/branding/app_mark_152.png',
                    width: 38,
                    height: 38,
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, _, _) => Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(Icons.explore_rounded, color: Colors.white, size: 21),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('INDOORNAV',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.6)),
                      Text(b?.name ?? 'Metropol İstanbul AVM',
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.72), fontSize: 11.5)),
                    ],
                  ),
                ),
                const OfflineBadge(compact: true),
              ],
            ),
            const SizedBox(height: 18),
            const Text('Nereye gitmek istersiniz?',
                style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            _SearchBar(
              onTap: () => HomeScreen._openSearch(context, state),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  final VoidCallback onTap;
  const _SearchBar({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: onTap,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Icon(Icons.search_rounded, size: 20, color: Color(0xFF7C8A9A)),
              SizedBox(width: 10),
              Expanded(
                child: Text('Mağaza, restoran veya hizmet ara',
                    style: TextStyle(fontSize: 13.5, color: Color(0xFF9AA7B6))),
              ),
              Icon(Icons.qr_code_scanner_rounded, size: 19, color: Color(0xFF7C8A9A)),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- rota kartı

class _RouteCard extends StatelessWidget {
  final AppState state;
  const _RouteCard({required this.state});

  @override
  Widget build(BuildContext context) {
    final start = state.startEndpoint?.name;
    final dest = state.destinationEndpoint;

    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(color: Color(0x0F1B3A6B), blurRadius: 22, offset: Offset(0, 8)),
        ],
      ),
      child: Column(
        children: [
          _Endpoint(
            color: MapPalette.routeStart,
            label: 'Başlangıç',
            value: start ?? 'Konumu seç (veya QR okut)',
            isEntrance: state.startEndpoint?.isEntrance ?? false,
            onTap: () => showEndpointPicker(
              context,
              state,
              asStart: true,
              onSearch: () => HomeScreen._openSearch(context, state, mode: SearchMode.start),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 9),
            child: Row(
              children: [
                Container(
                  width: 2,
                  height: 14,
                  color: const Color(0xFFE3E9F2),
                ),
              ],
            ),
          ),
          _Endpoint(
            color: MapPalette.routeEnd,
            label: 'Hedef',
            value: dest?.name ?? 'Hedef seçin',
            logoPath: dest?.place == null ? null : state.logoFor(dest!.place!),
            type: dest?.place?.placeType,
            isEntrance: dest?.isEntrance ?? false,
            onTap: () => showEndpointPicker(
              context,
              state,
              asStart: false,
              onSearch: () => HomeScreen._openSearch(context, state, mode: SearchMode.destination),
            ),
            trailing: dest == null
                ? null
                : IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => state.selectDestination(null),
                  ),
          ),
          const SizedBox(height: 14),
          _PreferenceChips(state: state),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: FilledButton.icon(
                  onPressed: dest == null
                      ? null
                      : () {
                          state.calculateRoute();
                          Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => NavigationScreen(state: state)));
                        },
                  icon: const Icon(Icons.navigation_rounded, size: 20),
                  label: const Text('Rota Oluştur'),
                ),
              ),
              const SizedBox(width: 8),
              _SquareAction(
                icon: Icons.map_rounded,
                tooltip: 'Kat planı',
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => MapScreen(state: state))),
              ),
              const SizedBox(width: 8),
              _SquareAction(
                icon: Icons.qr_code_scanner_rounded,
                tooltip: 'QR ile konum',
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => QrScannerScreen(state: state))),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Endpoint extends StatelessWidget {
  final Color color;
  final String label;
  final String value;
  final VoidCallback onTap;
  final Widget? trailing;
  final String? logoPath;
  final PlaceType? type;
  final bool isEntrance;

  const _Endpoint({
    required this.color,
    required this.label,
    required this.value,
    required this.onTap,
    this.trailing,
    this.logoPath,
    this.type,
    this.isEntrance = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            if (isEntrance)
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(Icons.door_sliding_rounded, size: 19, color: color),
              )
            else if (logoPath != null)
              PlaceLogo(type: type ?? PlaceType.store, name: value, logoPath: logoPath, size: 34, radius: 9)
            else
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: color, width: 4),
                ),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: const TextStyle(fontSize: 10.5, color: Color(0xFF9AA7B6), fontWeight: FontWeight.w700)),
                  const SizedBox(height: 1),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                  ),
                ],
              ),
            ),
            trailing ?? const Icon(Icons.chevron_right_rounded, color: Color(0xFFB0BEC5)),
          ],
        ),
      ),
    );
  }
}

class _PreferenceChips extends StatelessWidget {
  final AppState state;
  const _PreferenceChips({required this.state});

  static const _icons = {
    RoutePreference.shortest: Icons.straighten_rounded,
    RoutePreference.stairsFree: Icons.escalator_warning_rounded,
    RoutePreference.elevatorPreferred: Icons.elevator_rounded,
    RoutePreference.accessible: Icons.accessible_rounded,
  };

  @override
  Widget build(BuildContext context) {
    // Erişilebilirlik: chip'ler yatay kaydırma yerine sarar. Önceden
    // "Asansör tercihli" ekranın dışında yarım kalıyordu (375 px'te).
    return Wrap(
      spacing: 7,
      runSpacing: 7,
      children: [
        for (final p in RoutePreference.values)
          PillChip(
            icon: _icons[p],
            label: _shortLabel(p),
            selected: state.preference == p,
            onTap: () => state.setPreference(p),
          ),
      ],
    );
  }

  static String _shortLabel(RoutePreference p) => switch (p) {
        RoutePreference.shortest => 'En kısa',
        RoutePreference.stairsFree => 'Merdivensiz',
        RoutePreference.elevatorPreferred => 'Asansör tercihli',
        RoutePreference.accessible => 'Erişilebilir',
      };
}

class _SquareAction extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  const _SquareAction({required this.icon, required this.tooltip, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: const Color(0xFFF1F5FB),
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: onTap,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(icon, size: 21, color: AppTheme.primary),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- hizmetler

class _QuickServices extends StatelessWidget {
  final AppState state;
  const _QuickServices({required this.state});

  @override
  Widget build(BuildContext context) {
    final services = [
      (Icons.wc_rounded, 'Tuvalet', PlaceType.restroom, const Color(0xFF00897B)),
      (Icons.local_atm_rounded, 'ATM', PlaceType.atm, const Color(0xFF5D4037)),
      (Icons.info_outline_rounded, 'Danışma', PlaceType.information, const Color(0xFF1565C0)),
      (Icons.child_care_rounded, 'Bebek', PlaceType.babyCare, const Color(0xFF8E24AA)),
      (Icons.mosque_rounded, 'Mescit', PlaceType.prayerRoom, const Color(0xFF2E7D32)),
      (Icons.restaurant_rounded, 'Yemek', PlaceType.restaurant, const Color(0xFFEF6C00)),
    ];
    return Row(
      children: [
        for (final s in services)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: _ServiceButton(
                icon: s.$1,
                label: s.$2,
                color: s.$4,
                onTap: () => HomeScreen._openSearch(context, state, type: s.$3),
              ),
            ),
          ),
      ],
    );
  }
}

class _ServiceButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _ServiceButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Column(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(height: 6),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- kategoriler

class _CategoryGrid extends StatelessWidget {
  final AppState state;
  const _CategoryGrid({required this.state});

  @override
  Widget build(BuildContext context) {
    final cats = state.topCategories;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      // GridView varsayılan olarak ambient MediaQuery padding'ini uygular;
      // CustomScrollView içinde bu, başlık ile ilk satır arasında ~30 px'lik
      // istenmeyen boşluk bırakıyordu.
      padding: EdgeInsets.zero,
      clipBehavior: Clip.none,
      itemCount: cats.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        mainAxisExtent: 104,
      ),
      itemBuilder: (context, i) {
        final c = cats[i];
        final color = MapPalette.forCategory(c, PlaceType.store);
        final count = state.places.where((p) => p.categoryNames.contains(c)).length;
        return Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => HomeScreen._openSearch(context, state, category: c),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 7),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(_categoryIcon(c), size: 18, color: _darken(color)),
                  ),
                  const SizedBox(height: 5),
                  Flexible(
                    child: Text(
                      c,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, height: 1.1),
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text('$count',
                      style: const TextStyle(fontSize: 8.5, color: Color(0xFF9AA7B6), height: 1.0)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  static Color _darken(Color c) {
    final h = HSLColor.fromColor(c);
    return h.withLightness((h.lightness * 0.38).clamp(0.0, 1.0)).toColor();
  }

  static IconData _categoryIcon(String c) {
    final k = c.toLowerCase();
    if (k.contains('giyim') || k.contains('moda')) return Icons.checkroom_rounded;
    if (k.contains('ayakkabı')) return Icons.directions_run_rounded;
    if (k.contains('aksesuar') || k.contains('takı')) return Icons.diamond_rounded;
    if (k.contains('kozmetik') || k.contains('güzellik')) return Icons.spa_rounded;
    if (k.contains('spor')) return Icons.sports_basketball_rounded;
    if (k.contains('elektronik') || k.contains('teknoloji')) return Icons.devices_rounded;
    if (k.contains('market') || k.contains('gıda')) return Icons.shopping_basket_rounded;
    if (k.contains('cafe') || k.contains('kafe')) return Icons.local_cafe_rounded;
    if (k.contains('restoran') || k.contains('yeme')) return Icons.restaurant_rounded;
    if (k.contains('oyuncak')) return Icons.toys_rounded;
    if (k.contains('sinema')) return Icons.movie_rounded;
    if (k.contains('kitap')) return Icons.menu_book_rounded;
    if (k.contains('ev') || k.contains('mobilya')) return Icons.chair_rounded;
    if (k.contains('banka') || k.contains('döviz')) return Icons.account_balance_rounded;
    if (k.contains('eczane')) return Icons.local_pharmacy_rounded;
    if (k.contains('optik')) return Icons.visibility_rounded;
    if (k.contains('çocuk')) return Icons.child_friendly_rounded;
    if (k.contains('pet')) return Icons.pets_rounded;
    return Icons.storefront_rounded;
  }
}

// ---------------------------------------------------------------- yakınlar

class _NearbyHint extends StatelessWidget {
  final AppState state;
  const _NearbyHint({required this.state});

  @override
  Widget build(BuildContext context) {
    final b = state.building;
    final m = state.metadataSummary;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEDF3FB),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, size: 18, color: AppTheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Çalışma saatleri ${b?.openingHours ?? '10:00-22:00'}',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '${m['places']} yer · ${m['floors']} kat · ${m['nodes']} düğüm · tamamen çevrimdışı',
                  style: const TextStyle(fontSize: 10.5, color: Color(0xFF607D8B)),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: Color(0xFFB0BEC5), size: 18),
        ],
      ),
    );
  }
}
