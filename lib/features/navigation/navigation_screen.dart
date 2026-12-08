/// Adım adım navigasyon ekranı (brief §8).
///
/// Üstte ilerleme, ortada harita, altta büyük talimat kartı. Adımlar arasında
/// geçişte kamera adım noktasına odaklanır, kat değişince harita otomatik
/// değişir. 3B perspektif görünüm açılıp kapatılabilir.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../app_state.dart';
import '../../core/constants/app_constants.dart';
import '../map/location_shapes.dart';
import '../map/map_screen.dart' show FloorMapCache;
import '../map/map_palette.dart';
import '../map/svg_map_data.dart';
import '../map/widgets/floor_map_view.dart';
import 'models/step_controller.dart';
import 'voice/voice_guide.dart';

class NavigationScreen extends StatefulWidget {
  final AppState state;
  const NavigationScreen({super.key, required this.state});

  @override
  State<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends State<NavigationScreen> {
  SvgMapData? _mapData;
  LocationShapes _shapes = LocationShapes.empty;
  TurnByTurnController? _steps;
  bool _is3D = false;
  int _focusToken = 0;
  bool _arrived = false;

  /// Sesli yönlendirme (cihaz TTS motoru, çevrimdışı).
  final VoiceGuide _voice = VoiceGuide();
  bool _voiceOn = true;

  /// Talimat kartının gerçek yüksekliği (layout'ta ölçülür). Ölçek çubuğu,
  /// kuzey oku ve etiketler kartın altında kalmasın diye haritanın güvenli
  /// alanı buna göre ayarlanır.
  double _stepCardHeight = 240;

  AppState get s => widget.state;

  @override
  void initState() {
    super.initState();
    final route = s.route;
    if (route != null) {
      _steps = TurnByTurnController(route: route, graph: s.graph!);
      _steps!.addListener(_onStepChanged);
      // İlk talimat "Başlangıç: …" yalnızca bilgi verir, yön tarif etmez.
      // Kullanıcıyı doğrudan ilk gerçek adıma götür.
      if (_steps!.stepCount > 1 && _steps!.steps.first.text.startsWith('Başlangıç')) {
        _steps!.goTo(1);
      }
      final floor = _steps!.currentFloorNo;
      // İlk katı build sırasında değil, kare sonunda uygula.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        s.setFloor(floor);
        _loadFloor();
        _speakStart();
      });
    }
    _loadFloor();
    LocationShapes.load().then((sh) {
      if (mounted) setState(() => _shapes = sh);
    });
  }

  @override
  void dispose() {
    _steps?.removeListener(_onStepChanged);
    _steps?.dispose();
    _voice.dispose();
    super.dispose();
  }

  /// Navigasyon açılışında rota özetini sesli duyurur.
  void _speakStart() {
    final c = _steps;
    final route = s.route;
    if (c == null || route == null || !_voiceOn) return;
    _voice.speak(spokenRouteStart(
      destination: s.destinationEndpoint?.name,
      totalDistanceM: route.totalDistanceM,
    )).then((_) {
      if (!mounted || !_voiceOn) return;
      _voice.speakStep(c.current, index: c.index, stepCount: c.stepCount);
    });
  }

  void _toggleVoice() {
    setState(() => _voiceOn = !_voiceOn);
    _voice.enabled = _voiceOn;
    if (_voiceOn) {
      final c = _steps;
      if (c != null) {
        _voice.speakStep(c.current, index: c.index, stepCount: c.stepCount);
      }
    } else {
      _voice.stop();
    }
  }

  void _onStepChanged() {
    final c = _steps;
    if (c == null) return;
    if (s.currentFloorNo != c.currentFloorNo) {
      s.setFloor(c.currentFloorNo);
      _loadFloor();
    }
    setState(() => _focusToken++);
    // Adım değiştiğinde yeni talimatı sesli oku.
    if (_voiceOn) {
      _voice.speakStep(c.current, index: c.index, stepCount: c.stepCount);
    }
    if (c.isLast && !_arrived) {
      // varış adımına gelince kutlama
      setState(() => _arrived = true);
      if (_voiceOn) {
        _voice.speak(spokenArrival(
          destination: s.destinationEndpoint?.name,
          totalDistanceM: s.route?.totalDistanceM,
        ));
      }
    }
  }

  Future<void> _loadFloor() async {
    final floors = s.floors;
    if (floors.isEmpty) return;
    final floor = floors.firstWhere(
      (f) => f.levelNo == s.currentFloorNo,
      orElse: () => floors.first,
    );
    final data = await FloorMapCache.loadAsset(floor.mapAsset);
    if (mounted) setState(() => _mapData = data);
  }

  void _goTo(int i) {
    setState(() => _arrived = false);
    _steps?.goTo(i);
  }

  @override
  Widget build(BuildContext context) {
    final route = s.route;
    if (route == null || _steps == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Navigasyon')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.route, size: 56, color: Colors.grey),
              const SizedBox(height: 12),
              Text(s.routeError ?? 'Rota hesaplanamadı',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey)),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  s.calculateRoute();
                  setState(() {});
                },
                child: const Text('Tekrar dene'),
              ),
            ],
          ),
        ),
      );
    }

    final c = _steps!;
    return Scaffold(
      backgroundColor: MapPalette.floorSurface,
      body: Stack(
        children: [
          // Harita tam ekran: arka planda hiç boş kutu kalmaz, plan büyük
          // görünür. Üst bar ve talimat kartı üzerine yerleşir; adım noktası
          // `visibleCenter` ile ikisinin ARASINDAKİ banda ortalanır.
          Positioned.fill(
            child: _mapData == null
                ? const Center(child: CircularProgressIndicator())
                : FloorMapView(
                    mapData: _mapData!,
                    floorNo: s.currentFloorNo,
                    graph: s.graph,
                    route: route,
                    startNode: s.graph?.nodes[route.nodeIds.first],
                    showStartMarker: false,
                    endNode: s.graph?.nodes[route.nodeIds.last],
                    userNode: s.userNode,
                    shapes: _shapes,
                    locationTitles: s.locationTitles,
                    locationPlaceTypes: s.locationPlaceTypes,
                    locationCategories: s.locationCategories,
                    is3D: _is3D,
                    onToggle3D: () => setState(() => _is3D = !_is3D),
                    focusPoint: c.current.point,
                    focusBounds: _focusBounds(c),
                    focusToken: _focusToken,
                    routeProgress: c.routeFraction,
                    activePoint: c.current.point,
                    activeFloor: c.current.floorNo,
                    visibleCenterY: 0.52,
                    // Üst bar (~176 px) ve talimat kartı (~230 px) altında
                    // kalan bölgeye etiket/ölçek basılmaz.
                    overlayInsets: EdgeInsets.fromLTRB(6, 190, 52, _stepCardHeight + 14),
                    showModeBadge: false,
                    controlsBottom: _stepCardHeight + 18,
                  ),
          ),
          SafeArea(
            child: Column(
              children: [
                _TopBar(
                  state: s,
                  controller: c,
                  onExit: () => Navigator.of(context).maybePop(),
                  is3D: _is3D,
                  onToggle3D: () => setState(() => _is3D = !_is3D),
                  onOpenSteps: () => _showAllSteps(c),
                  voiceOn: _voiceOn,
                  onToggleVoice: _toggleVoice,
                  onFloorChanged: (f) {
                    s.setFloor(f);
                    _loadFloor();
                  },
                ),
                const Spacer(),
                _MeasureSize(
                  onSize: (sz) {
                    if (mounted && (sz.height - _stepCardHeight).abs() > 1) {
                      setState(() => _stepCardHeight = sz.height);
                    }
                  },
                  child: _StepCard(
                    controller: c,
                    onPrevious: c.isFirst ? null : () => _goTo(c.index - 1),
                    onNext: c.isLast
                        ? () => setState(() => _arrived = true)
                        : () => _goTo(c.index + 1),
                  ),
                ),
              ],
            ),
          ),
          if (_arrived)
            _ArrivalOverlay(
              destination: s.destinationEndpoint?.name ?? 'Hedef',
              totalDistance: route.distanceText,
              totalTime: route.timeText,
              onClose: () => setState(() => _arrived = false),
              onFinish: () {
                s.clearRoute();
                Navigator.of(context).maybePop();
              },
            ),
        ],
      ),
    );
  }

  /// Bu adımda görünmesi gereken SVG alanı.
  ///
  /// Yalnızca "şu anki nokta → sıradaki dönüş" bandını almak yetmiyordu:
  /// "65 m ilerleyin" gibi uzun düz adımlarda sıradaki dönüş 2 m ötede
  /// olduğu için kamera ~12 m'lik bir alana kilitleniyor ve yolun devamı
  /// ekran dışında kalıyordu. Bu yüzden kalan koridoru (üst sınırla)
  /// kadraja dahil ediyoruz: kullanıcı hem yönü hem dönüşü görür.
  Rect? _focusBounds(TurnByTurnController c) {
    final p = c.current.point;
    if (p == null) return null;
    const maxSpanUnits = 430.0; // ≈ 73 m: daha fazlası detayı kaybettirir

    final pts = <Offset>[p];
    final g = s.graph;
    final r = s.route;
    if (g != null && r != null) {
      final line = r.polylineOnFloor(c.currentFloorNo, g);
      var started = false;
      var travelled = 0.0;
      for (final q in line) {
        if (!started) {
          if ((q - p).distance < 1.0) started = true;
          continue;
        }
        travelled += (q - pts.last).distance;
        if (travelled > maxSpanUnits) break;
        pts.add(q);
      }
    }

    var rect = Rect.fromPoints(pts.first, pts.first);
    for (final q in pts.skip(1)) {
      rect = rect.expandToInclude(Rect.fromPoints(q, q));
    }
    // Tek nokta kaldıysa (kalan sadece dikey geçişe çıkıyorsa) makul bir
    // çevre göster.
    if (rect.longestSide < 60) {
      rect = Rect.fromCenter(center: rect.center, width: 240, height: 240);
    }
    final pad = math.max(45.0, rect.longestSide * 0.22);
    return rect.inflate(pad);
  }

  void _showAllSteps(TurnByTurnController c) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        maxChildSize: 0.9,
        builder: (context, scroll) => ListView.builder(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          itemCount: c.stepCount,
          itemBuilder: (context, i) {
            final ins = c.steps[i];
            final active = i == c.index;
            return ListTile(
              onTap: () {
                Navigator.of(context).pop();
                _goTo(i);
              },
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              tileColor: active ? MapPalette.route.withValues(alpha: 0.08) : null,
              leading: CircleAvatar(
                radius: 18,
                backgroundColor: active ? MapPalette.route : const Color(0xFFEDF1F7),
                child: Icon(ins.iconData,
                    size: 19, color: active ? Colors.white : const Color(0xFF455A64)),
              ),
              title: Text(ins.text,
                  style: TextStyle(fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
              subtitle: Text(
                [
                  floorName(ins.floorNo),
                  if (ins.distanceM > 0) '${ins.distanceM.round()} m',
                ].join(' · '),
              ),
              trailing: active
                  ? const Icon(Icons.navigation_rounded, color: MapPalette.route)
                  : Text('${i + 1}', style: const TextStyle(color: Colors.grey)),
            );
          },
        ),
      ),
    );
  }
}

/// Alt talimat kartının gerçek yüksekliğini LAYOUT sırasında ölçer.
///
/// Önceki sürüm `GlobalKey.currentContext` üzerinden okuyordu; widget ağacı
/// yenilenirken eski/detached kutuyu yakalayıp yanlış yükseklik veriyor, bu
/// yüzden ölçek çubuğu talimat kartının altında kalıyordu.
class _MeasureSize extends SingleChildRenderObjectWidget {
  final ValueChanged<Size> onSize;

  const _MeasureSize({required this.onSize, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMeasureSize(onSize);

  @override
  void updateRenderObject(BuildContext context, _RenderMeasureSize renderObject) {
    renderObject.onSize = onSize;
  }
}

class _RenderMeasureSize extends RenderProxyBox {
  ValueChanged<Size> onSize;
  Size? _last;

  _RenderMeasureSize(this.onSize);

  @override
  void performLayout() {
    super.performLayout();
    final s = size;
    if (_last == s) return;
    _last = s;
    // Layout sırasında setState çağrılamaz: kare sonuna bırak.
    WidgetsBinding.instance.addPostFrameCallback((_) => onSize(s));
  }
}

// ---------------------------------------------------------------- üst bar

class _TopBar extends StatelessWidget {
  final AppState state;
  final TurnByTurnController controller;
  final VoidCallback onExit;
  final VoidCallback onToggle3D;
  final bool is3D;
  final VoidCallback onOpenSteps;
  final ValueChanged<int> onFloorChanged;
  final bool voiceOn;
  final VoidCallback onToggleVoice;

  const _TopBar({
    required this.state,
    required this.controller,
    required this.onExit,
    required this.onToggle3D,
    required this.is3D,
    required this.onOpenSteps,
    required this.onFloorChanged,
    required this.voiceOn,
    required this.onToggleVoice,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 8, 10, 0),
      padding: const EdgeInsets.fromLTRB(6, 8, 10, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                onPressed: onExit,
                icon: const Icon(Icons.close_rounded),
                tooltip: 'Kapat',
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${controller.index + 1} / ${controller.stepCount}. adım',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_fmtDistance(controller.remainingDistanceM)} · ${_fmtDuration(controller.remainingTimeSec)} kaldı',
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF607D8B)),
                    ),
                  ],
                ),
              ),
              _Pill(
                icon: Icons.directions_walk_rounded,
                label: floorName(controller.currentFloorNo),
              ),
              const SizedBox(width: 6),
              _IconAction(
                icon: voiceOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                active: voiceOn,
                onTap: onToggleVoice,
                tooltip: voiceOn ? 'Sesli yönlendirme açık' : 'Sesli yönlendirme kapalı',
              ),
              const SizedBox(width: 4),
              _IconAction(
                icon: is3D ? Icons.view_in_ar : Icons.map_outlined,
                active: is3D,
                onTap: onToggle3D,
                tooltip: '3B / 2B',
              ),
              const SizedBox(width: 4),
              _IconAction(
                icon: Icons.list_alt_rounded,
                onTap: onOpenSteps,
                tooltip: 'Tüm adımlar',
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: controller.progress.clamp(0.02, 1.0),
              minHeight: 6,
              backgroundColor: const Color(0xFFE6ECF3),
              valueColor: const AlwaysStoppedAnimation(MapPalette.route),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 42,
            child: FloorSelector(
              currentFloorNo: state.currentFloorNo,
              onChanged: onFloorChanged,
              routeFloors: state.route?.floorSequence.toSet() ?? const {},
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String label;
  const _Pill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFEDF3FB),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: MapPalette.route),
          const SizedBox(width: 3),
          Text(label,
              style: const TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w700, color: MapPalette.route)),
        ],
      ),
    );
  }
}

class _IconAction extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  final bool active;
  const _IconAction({
    required this.icon,
    required this.onTap,
    required this.tooltip,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? MapPalette.route : const Color(0xFFF0F3F7),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: SizedBox(
            width: 34,
            height: 34,
            child: Icon(icon, size: 18, color: active ? Colors.white : const Color(0xFF455A64)),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- talimat kartı

class _StepCard extends StatelessWidget {
  final TurnByTurnController controller;
  final VoidCallback? onPrevious;
  final VoidCallback onNext;

  const _StepCard({
    required this.controller,
    required this.onPrevious,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final ins = controller.current;
    final next = controller.nextStep;
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 22, offset: Offset(0, 10))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0066F5), Color(0xFF004BB5)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(ins.iconData, color: Colors.white, size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ins.text,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17, height: 1.2),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        floorName(ins.floorNo),
                        if (ins.distanceM > 0) '${ins.distanceM.round()} m',
                      ].join(' · '),
                      style: const TextStyle(fontSize: 12, color: Color(0xFF607D8B)),
                    ),
                  ],
                ),
              ),
              if (!controller.isLast)
                IconButton(
                  onPressed: onNext,
                  style: IconButton.styleFrom(backgroundColor: const Color(0xFFEDF3FB)),
                  icon: const Icon(Icons.arrow_forward_rounded, color: MapPalette.route),
                  tooltip: 'Sonraki adım',
                ),
            ],
          ),
          if (next != null && !controller.isLast) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF6F8FB),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Text('Sonra:',
                      style: TextStyle(fontSize: 11.5, color: Color(0xFF90A4AE), fontWeight: FontWeight.w600)),
                  const SizedBox(width: 6),
                  Icon(next.iconData, size: 15, color: const Color(0xFF546E7A)),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      next.text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              SizedBox(
                width: 104,
                child: OutlinedButton.icon(
                  onPressed: onPrevious,
                  icon: const Icon(Icons.arrow_back_rounded, size: 17),
                  label: const Text('Önceki', style: TextStyle(fontSize: 12.5)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: onNext,
                  icon: Icon(
                    controller.isLast ? Icons.check_circle_rounded : Icons.arrow_forward_rounded,
                    size: 19,
                  ),
                  label: Text(controller.isLast ? 'Varışa ulaştım' : 'Sonraki adım'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- varış

class _ArrivalOverlay extends StatelessWidget {
  final String destination;
  final String totalDistance;
  final String totalTime;
  final VoidCallback onClose;
  final VoidCallback onFinish;

  const _ArrivalOverlay({
    required this.destination,
    required this.totalDistance,
    required this.totalTime,
    required this.onClose,
    required this.onFinish,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.35),
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.85, end: 1),
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutBack,
            builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
            child: Container(
              margin: const EdgeInsets.all(28),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 74,
                    height: 74,
                    decoration: const BoxDecoration(
                      color: Color(0xFFE8F5E9),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.check_rounded, size: 44, color: Color(0xFF2E7D32)),
                  ),
                  const SizedBox(height: 16),
                  const Text('Hedefe ulaştınız!',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Text(destination,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 14, color: Color(0xFF607D8B))),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _stat(Icons.straighten_rounded, totalDistance, 'mesafe'),
                      const SizedBox(width: 28),
                      _stat(Icons.schedule_rounded, totalTime, 'süre'),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: onClose,
                          child: const Text('Haritaya dön'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: onFinish,
                          child: const Text('Bitir'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _stat(IconData icon, String value, String label) {
    return Column(
      children: [
        Icon(icon, size: 18, color: MapPalette.route),
        const SizedBox(height: 4),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        Text(label, style: const TextStyle(fontSize: 10.5, color: Color(0xFF90A4AE))),
      ],
    );
  }
}

// ---------------------------------------------------------------- biçim

String _fmtDistance(double m) =>
    m < 1000 ? '${m.round()} m' : '${(m / 1000).toStringAsFixed(1)} km';

String _fmtDuration(double sec) {
  final min = (sec / 60).floor();
  if (min <= 0) return '${sec.round()} sn';
  return '$min dk';
}
