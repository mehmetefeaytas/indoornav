/// Mağaza arama ekranı: ada/kategoriye/türe göre SQLite arama + logolu kartlar.
library;

import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../core/constants/app_constants.dart';
import '../../core/models/models.dart';
import '../../shared/theme/app_theme.dart';
import '../../shared/widgets/pill_chip.dart';
import '../../shared/widgets/place_logo.dart';
import '../map/map_palette.dart';

enum SearchMode { browse, start, destination }

class SearchScreen extends StatefulWidget {
  final AppState state;
  final SearchMode mode;
  final String? initialCategory;
  final PlaceType? initialType;

  const SearchScreen({
    super.key,
    required this.state,
    this.mode = SearchMode.browse,
    this.initialCategory,
    this.initialType,
  });

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  List<Place> _results = [];
  String? _category;
  PlaceType? _type;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _category = widget.initialCategory;
    _type = widget.initialType;
    _run();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final query = _controller.text.trim();

    // Boş sorgu + filtre yok: bellekdeki yer listesi anında gösterilir
    // (SQLite turu beklemeden; ağ yok, tamamen yerel).
    if (query.isEmpty) {
      var instant = widget.state.places.toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      if (_category != null) {
        instant = instant.where((p) => p.categoryNames.contains(_category)).toList();
      }
      if (_type != null) {
        instant = instant.where((p) => p.placeType == _type).toList();
      }
      if (instant.isNotEmpty || _category == null) {
        if (mounted) {
          setState(() {
            _results = instant;
            _loading = false;
          });
        }
        if (_category == null && _type == null) return;
      }
    }

    setState(() => _loading = true);
    var results = await widget.state.searchPlaces(query, category: _category);
    if (_type != null) {
      results = results.where((p) => p.placeType == _type).toList();
    }
    if (!mounted) return;
    setState(() {
      _results = results;
      _loading = false;
    });
  }

  void _select(Place p) {
    switch (widget.mode) {
      case SearchMode.start:
        widget.state.selectStart(p);
      case SearchMode.destination:
        widget.state.selectDestination(p);
      case SearchMode.browse:
        widget.state.selectDestination(p);
    }
    Navigator.of(context).pop();
  }

  String get _title => switch (widget.mode) {
        SearchMode.start => 'Başlangıç seç',
        SearchMode.destination => 'Hedef seç',
        _ => _type?.label ?? _category ?? 'Tüm Yerler',
      };

  @override
  Widget build(BuildContext context) {
    final cats = widget.state.topCategories;
    return Scaffold(
      appBar: AppBar(title: Text(_title)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: TextField(
              controller: _controller,
              autofocus: widget.mode != SearchMode.browse,
              onChanged: (_) => _run(),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Mağaza, restoran veya hizmet ara…',
                prefixIcon: const Icon(Icons.search_rounded, size: 21),
                suffixIcon: _controller.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear_rounded, size: 19),
                        onPressed: () {
                          _controller.clear();
                          _run();
                        },
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 7),
                  child: PillChip(
                    label: 'Tümü',
                    selected: _category == null && _type == null,
                    onTap: () => setState(() {
                      _category = null;
                      _type = null;
                      _run();
                    }),
                  ),
                ),
                for (final c in cats)
                  Padding(
                    padding: const EdgeInsets.only(right: 7),
                    child: PillChip(
                      label: c,
                      selected: _category == c,
                      onTap: () => setState(() {
                        _category = _category == c ? null : c;
                        _type = null;
                        _run();
                      }),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 2),
            child: Row(
              children: [
                Text(
                  '${_results.length} sonuç',
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF9AA7B6), fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _results.isEmpty
                    ? _EmptyState(query: _controller.text)
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                        itemCount: _results.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 9),
                        itemBuilder: (context, i) {
                          final p = _results[i];
                          return _PlaceCard(
                            place: p,
                            logoPath: widget.state.logoFor(p),
                            onTap: () => _select(p),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final String query;
  const _EmptyState({required this.query});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search_off_rounded, size: 52, color: Colors.grey.shade400),
          const SizedBox(height: 10),
          Text(
            query.isEmpty ? 'Sonuç bulunamadı' : '"$query" için sonuç yok',
            style: const TextStyle(color: Color(0xFF7C8A9A), fontSize: 13.5),
          ),
        ],
      ),
    );
  }
}

class _PlaceCard extends StatelessWidget {
  final Place place;
  final String? logoPath;
  final VoidCallback onTap;

  const _PlaceCard({required this.place, required this.logoPath, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = MapPalette.forCategory(
        place.categoryNames.isNotEmpty ? place.categoryNames.first : null, place.placeType);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(11),
          child: Row(
            children: [
              PlaceLogo(
                type: place.placeType,
                name: place.name,
                logoPath: logoPath,
                size: 46,
                radius: 12,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (place.categoryNames.isNotEmpty) ...[
                          CategoryBadge(label: place.categoryNames.first, type: place.placeType),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            place.floorText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, color: Color(0xFF9AA7B6)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.chevron_right_rounded, size: 18, color: AppTheme.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
