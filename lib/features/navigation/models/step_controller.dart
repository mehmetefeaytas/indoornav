/// Adım adım (turn-by-turn) navigasyon mantığı — arayüzden bağımsız,
/// birim testine uygun.
library;

import 'package:flutter/foundation.dart';

import '../../../core/models/models.dart';
import 'route_models.dart';

class TurnByTurnController extends ChangeNotifier {
  final RouteResult route;
  final NavGraph graph;

  /// Talimat → rota üzerindeki düğüm indeksi (ilerleme çubuğu için).
  late final List<int> _stepNodeIndex;
  late final List<double> _cumulative;

  int _index = 0;

  TurnByTurnController({required this.route, required this.graph}) {
    _stepNodeIndex = [for (final ins in route.instructions) _nearestNodeIndex(ins)];
    _cumulative = _buildCumulative();
  }

  List<RouteInstruction> get steps => route.instructions;
  int get index => _index;
  int get stepCount => steps.length;
  RouteInstruction get current => steps[_index.clamp(0, steps.length - 1)];
  RouteInstruction? get nextStep => _index + 1 < steps.length ? steps[_index + 1] : null;
  bool get isFirst => _index <= 0;
  bool get isLast => _index >= steps.length - 1;

  /// 0..1 adım ilerlemesi (görsel çubuk).
  double get progress => steps.length <= 1 ? 1 : _index / (steps.length - 1);

  /// Rota poliline üzerindeki gerçek ilerleme (0..1) — haritada yürünen kısım.
  double get routeFraction {
    if (route.nodeIds.length < 2) return 0;
    final nodeIdx = _stepNodeIndex[_index.clamp(0, _stepNodeIndex.length - 1)];
    return (nodeIdx / (route.nodeIds.length - 1)).clamp(0.0, 1.0);
  }

  /// Kalan mesafe (metre) — bulunulan adımdan varışa.
  double get remainingDistanceM {
    if (_cumulative.isEmpty) return route.totalDistanceM;
    final nodeIdx = _stepNodeIndex[_index.clamp(0, _stepNodeIndex.length - 1)];
    final total = _cumulative.last;
    final done = _cumulative[nodeIdx.clamp(0, _cumulative.length - 1)];
    return (total - done).clamp(0.0, total);
  }

  /// Kalan süre (saniye) — kalan mesafenin ortalama hızla tahmini.
  double get remainingTimeSec {
    if (route.totalDistanceM <= 0) return 0;
    final ratio = remainingDistanceM / route.totalDistanceM;
    return route.totalTimeSec * ratio;
  }

  int get currentFloorNo => current.floorNo;

  void next() {
    if (isLast) return;
    _index++;
    notifyListeners();
  }

  void previous() {
    if (isFirst) return;
    _index--;
    notifyListeners();
  }

  void goTo(int i) {
    final target = i.clamp(0, steps.length - 1);
    if (target == _index) return;
    _index = target;
    notifyListeners();
  }

  void reset() {
    if (_index == 0) return;
    _index = 0;
    notifyListeners();
  }

  // -------------------------------------------------------------- iç yardımcı

  List<double> _buildCumulative() {
    final ids = route.nodeIds;
    final out = <double>[0];
    for (var i = 1; i < ids.length; i++) {
      final a = graph.nodes[ids[i - 1]];
      final b = graph.nodes[ids[i]];
      double d = 0;
      if (a != null && b != null) {
        d = (b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y);
        d = d <= 0 ? 0 : d;
      }
      out.add(out.last + d);
    }
    // Piksel uzunluğu → metre ölçeği (kalibrasyon: 1 SVG birimi ≈ 0.17 m)
    const metersPerUnit = 0.17;
    final scale = out.last <= 0 ? 0.0 : route.totalDistanceM / out.last;
    final unit = scale > 0 ? scale : metersPerUnit;
    return [for (final v in out) v * unit];
  }

  int _nearestNodeIndex(RouteInstruction ins) {
    final p = ins.point;
    if (p == null || route.nodeIds.isEmpty) return 0;
    var best = 0;
    var bestD = double.infinity;
    for (var i = 0; i < route.nodeIds.length; i++) {
      final n = graph.nodes[route.nodeIds[i]];
      if (n == null || n.floorNo != ins.floorNo) continue;
      final d = (n.x - p.dx) * (n.x - p.dx) + (n.y - p.dy) * (n.y - p.dy);
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return best;
  }
}
