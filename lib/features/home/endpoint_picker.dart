/// Uç nokta seçimi: başlangıç/hedef için giriş-çıkış noktaları veya mağaza.
///
/// Giriş/çıkışlar resmî kat planındaki giriş oklarından türetildiği için adları
/// "kat + sıra" biçimindedir; kartta bu bilgi açıkça yazar.
library;

import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../core/constants/app_constants.dart';
import '../../core/models/models.dart';
import '../../shared/widgets/pill_chip.dart';
import '../map/map_palette.dart';

/// Başlangıç/hedef için alt sayfa: giriş-çıkış listesi + mağaza araması.
Future<void> showEndpointPicker(
  BuildContext context,
  AppState state, {
  required bool asStart,
  required VoidCallback onSearch,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(sheetContext).size.height * 0.82,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Row(
                children: [
                  Icon(asStart ? Icons.trip_origin_rounded : Icons.place_rounded,
                      size: 18, color: asStart ? MapPalette.routeStart : MapPalette.routeEnd),
                  const SizedBox(width: 8),
                  Text(
                    asStart ? 'Başlangıç seç' : 'Hedef seç',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    onSearch();
                  },
                  icon: const Icon(Icons.search_rounded, size: 19),
                  label: const Text('Mağaza, restoran veya hizmet ara'),
                  style: OutlinedButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  ),
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 6),
              child: Text(
                'GİRİŞ / ÇIKIŞ NOKTALARI',
                style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: Color(0xFF7C8A9A)),
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                itemCount: state.entrancesByFloor.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final e = state.entrancesByFloor[i];
                  return _EntranceTile(
                    entrance: e,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      if (asStart) {
                        state.selectStartEntrance(e);
                      } else {
                        state.selectDestinationEntrance(e);
                      }
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Ana ekrandaki giriş/çıkış çipine dokununca: başlangıç mı hedef mi?
Future<void> showEntranceActions(BuildContext context, AppState state, Entrance e) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F0FE),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.door_sliding_rounded,
                      color: MapPalette.route, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.name,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text('${e.floorText} · giriş ve çıkış olarak kullanılır',
                          style: const TextStyle(fontSize: 11.5, color: Color(0xFF7C8A9A))),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      state.selectStartEntrance(e);
                    },
                    icon: const Icon(Icons.trip_origin_rounded, size: 18),
                    label: const Text('Başlangıç yap'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      state.selectDestinationEntrance(e);
                    },
                    style: FilledButton.styleFrom(backgroundColor: MapPalette.routeEnd),
                    icon: const Icon(Icons.place_rounded, size: 18),
                    label: const Text('Hedef yap'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Giriş noktaları resmî kat planındaki giriş oklarından türetildi; '
              'adlar kaynakta etiketli değildir.',
              style: TextStyle(fontSize: 10.5, color: Color(0xFF90A4AE), height: 1.3),
            ),
          ],
        ),
      ),
    ),
  );
}

class _EntranceTile extends StatelessWidget {
  final Entrance entrance;
  final VoidCallback onTap;

  const _EntranceTile({required this.entrance, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F0FE),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(Icons.door_sliding_rounded,
                    size: 20, color: MapPalette.route),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entrance.name,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                    const SizedBox(height: 2),
                    Text('Giriş ve çıkış noktası · ${floorName(entrance.floorNo)}',
                        style: const TextStyle(fontSize: 11, color: Color(0xFF90A4AE))),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Color(0xFFB0BEC5), size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ana ekran için giriş/çıkış çip şeridi (kaydırılabilir).
class EntranceChipStrip extends StatelessWidget {
  final AppState state;
  final void Function(Entrance e) onTap;

  const EntranceChipStrip({super.key, required this.state, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final list = state.entrancesByFloor;
    if (list.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(width: 7),
        itemBuilder: (context, i) {
          final e = list[i];
          // Çip etiketi kısa tutulur ("P1 · Giriş 1"); tam ad alt sayfada.
          final label = '${e.floorLabel} · ${e.shortName.replaceAll('Giriş/Çıkış', 'Giriş')}';
          return PillChip(
            icon: Icons.door_sliding_rounded,
            label: label,
            onTap: () => onTap(e),
          );
        },
      ),
    );
  }
}
