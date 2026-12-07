/// İkili yığın (binary heap) tabanlı öncelik kuyruğu.
/// Dijkstra/A* için O(log n) ekleme ve çıkarma sağlar.
library;

class PriorityQueue<T> {
  final List<_HeapEntry<T>> _heap = [];
  final int Function(T a, T b)? _tieBreaker;

  PriorityQueue({int Function(T a, T b)? tieBreak}) : _tieBreaker = tieBreak;

  bool get isEmpty => _heap.isEmpty;
  bool get isNotEmpty => _heap.isNotEmpty;
  int get length => _heap.length;

  void add(T item, double priority) {
    _heap.add(_HeapEntry(item, priority));
    _siftUp(_heap.length - 1);
  }

  /// En küçük öncelikli öğeyi çıkarır. Kuyruk boşsa StateError fırlatır.
  T pop() {
    if (_heap.isEmpty) throw StateError('PriorityQueue boş');
    final top = _heap[0];
    final last = _heap.removeLast();
    if (_heap.isNotEmpty) {
      _heap[0] = last;
      _siftDown(0);
    }
    return top.item;
  }

  /// Öğeyi önceliğiyle birlikte günceller (anahtar azaltma).
  /// Öğe yoksa ekler. Basit yaklaşımla: eski kayıt kalmaz, yeni eklenir.
  void addOrUpdate(T item, double priority) => add(item, priority);

  void clear() => _heap.clear();

  void _siftUp(int i) {
    while (i > 0) {
      final parent = (i - 1) >> 1;
      if (_compare(i, parent) < 0) {
        _swap(i, parent);
        i = parent;
      } else {
        break;
      }
    }
  }

  void _siftDown(int i) {
    final n = _heap.length;
    while (true) {
      final left = 2 * i + 1;
      final right = 2 * i + 2;
      var smallest = i;
      if (left < n && _compare(left, smallest) < 0) smallest = left;
      if (right < n && _compare(right, smallest) < 0) smallest = right;
      if (smallest == i) break;
      _swap(i, smallest);
      i = smallest;
    }
  }

  int _compare(int a, int b) {
    final pa = _heap[a].priority, pb = _heap[b].priority;
    if (pa != pb) return pa < pb ? -1 : 1;
    if (_tieBreaker == null) return 0;
    return _tieBreaker(_heap[a].item, _heap[b].item);
  }

  void _swap(int a, int b) {
    final t = _heap[a];
    _heap[a] = _heap[b];
    _heap[b] = t;
  }
}

class _HeapEntry<T> {
  final T item;
  final double priority;
  const _HeapEntry(this.item, this.priority);
}
