/// Uygulama genelinde kullanılan sabitler ve enumerasyonlar.
library;

/// QR kod içerik formatı:
/// `INDOORNAV:METROPOL:FLOOR_{katNo}:{konumId}`
/// Ayrıca yalın konum ID'si (`KE2_store_56`) de kabul edilir.
class QrFormat {
  static const prefix = 'INDOORNAV';
  static const building = 'METROPOL';

  static String encode({required int floorNo, required String locationId}) =>
      '$prefix:$building:FLOOR_${_floorToken(floorNo)}:$locationId';

  static String _floorToken(int floorNo) => floorNo < 0 ? 'N${-floorNo}' : '$floorNo';

  /// QR içeriğini ayrıştırır → (katNo?, locationId)
  /// Geçersiz biçimde locationId null döner.
  static ({int? floorNo, String? locationId}) decode(String raw) {
    final s = raw.trim();
    final parts = s.split(':');
    if (parts.length == 4 &&
        parts[0] == prefix &&
        parts[1] == building &&
        parts[2].startsWith('FLOOR_')) {
      final token = parts[2].substring('FLOOR_'.length);
      final int? floorNo;
      if (token.startsWith('N')) {
        floorNo = int.tryParse(token.substring(1)) == null ? null : -int.parse(token.substring(1));
      } else {
        floorNo = int.tryParse(token);
      }
      return (floorNo: floorNo, locationId: parts[3]);
    }
    // yalın konum ID (ör. KE2_wc_01)
    if (RegExp(r'^(KE?\d+|K0)_[a-z]+_\w+$').hasMatch(s)) {
      return (floorNo: _floorNoOf(s), locationId: s);
    }
    return (floorNo: null, locationId: null);
  }

  /// `KE3_*→-3, KE2_*→-2, KE1_*→-1, K0_*→0`
  static int? _floorNoOf(String locationId) {
    final m = RegExp(r'^(KE(\d+)|K(\d+))_').firstMatch(locationId);
    if (m == null) return null;
    if (m.group(2) != null) return -int.parse(m.group(2)!);
    return int.parse(m.group(3)!);
  }
}

/// Graf düğüm tipleri (brief §5).
enum NodeType {
  entrance,
  exit,
  store,
  restaurant,
  cafe,
  cinema,
  entertainment,
  market,
  restroom,
  babyCare,
  prayerRoom,
  information,
  atm,
  valet,
  servicePoint,
  corridor,
  junction,
  elevator,
  stairs,
  escalator,
  parking;

  static NodeType parse(String s) {
    final name = _camelToSnakeMap[s] ?? s.toLowerCase();
    return NodeType.values.firstWhere((e) => e.name == name, orElse: () => NodeType.corridor);
  }

  String get label => switch (this) {
        entrance => 'Giriş',
        exit => 'Çıkış',
        store => 'Mağaza',
        restaurant => 'Restoran',
        cafe => 'Kafe',
        cinema => 'Sinema',
        entertainment => 'Eğlence',
        market => 'Market',
        restroom => 'Tuvalet',
        babyCare => 'Bebek Bakım Odası',
        prayerRoom => 'Mescit',
        information => 'Danışma',
        atm => 'ATM',
        valet => 'Vale',
        servicePoint => 'Hizmet Noktası',
        corridor => 'Koridor',
        junction => 'Kavşak',
        elevator => 'Asansör',
        stairs => 'Merdiven',
        escalator => 'Yürüyen Merdiven',
        parking => 'Otopark',
      };

  static const _camelToSnakeMap = {
    'BABY_CARE': 'babyCare',
    'PRAYER_ROOM': 'prayerRoom',
    'SERVICE_POINT': 'servicePoint',
  };
}

/// Kenar tipleri (brief §5).
enum EdgeType {
  corridor,
  doorway,
  stairs,
  elevator,
  escalator;

  static EdgeType parse(String s) => EdgeType.values.firstWhere(
        (e) => e.name.toUpperCase() == s,
        orElse: () => EdgeType.corridor,
      );

  bool get isVertical => this == stairs || this == elevator || this == escalator;
}

/// Yer tipleri (mağaza/hizmet) — arayüz kategorilendirilmesi için.
enum PlaceType {
  store,
  restaurant,
  cafe,
  entertainment,
  market,
  restroom,
  babyCare,
  prayerRoom,
  information,
  atm,
  valet,
  servicePoint;

  static PlaceType parse(String s) {
    final v = s.toUpperCase();
    if (v.startsWith('RESTAURANT')) return PlaceType.restaurant;
    if (v.startsWith('CAFE')) return PlaceType.cafe;
    if (v.startsWith('ENTERTAINMENT')) return PlaceType.entertainment;
    if (v.startsWith('MARKET')) return PlaceType.market;
    if (v.startsWith('RESTROOM')) return PlaceType.restroom;
    if (v.startsWith('BABY_CARE')) return PlaceType.babyCare;
    if (v.startsWith('PRAYER_ROOM')) return PlaceType.prayerRoom;
    if (v.startsWith('INFORMATION')) return PlaceType.information;
    if (v.startsWith('ATM')) return PlaceType.atm;
    if (v.startsWith('VALET')) return PlaceType.valet;
    if (v.startsWith('SERVICE_POINT')) return PlaceType.servicePoint;
    return PlaceType.store;
  }

  String get label => switch (this) {
        store => 'Mağaza',
        restaurant => 'Restoran',
        cafe => 'Kafe',
        entertainment => 'Eğlence',
        market => 'Market',
        restroom => 'Tuvalet',
        babyCare => 'Bebek Bakım',
        prayerRoom => 'Mescit',
        information => 'Danışma',
        atm => 'ATM',
        valet => 'Vale',
        servicePoint => 'Hizmet',
      };

  NodeType get nodeType => switch (this) {
        store => NodeType.store,
        restaurant => NodeType.restaurant,
        cafe => NodeType.cafe,
        entertainment => NodeType.entertainment,
        market => NodeType.market,
        restroom => NodeType.restroom,
        babyCare => NodeType.babyCare,
        prayerRoom => NodeType.prayerRoom,
        information => NodeType.information,
        atm => NodeType.atm,
        valet => NodeType.valet,
        servicePoint => NodeType.servicePoint,
      };
}

/// Navigasyon tercihi (brief §11) — graf filtresine doğrudan uygulanır.
enum RoutePreference {
  shortest('En kısa rota'),
  stairsFree('Merdivensiz rota'),
  elevatorPreferred('Asansör tercihli'),
  accessible('Erişilebilir rota');

  const RoutePreference(this.label);
  final String label;

  String get description => switch (this) {
        shortest => 'Tüm geçişler açık',
        stairsFree => 'Merdiven kullanılmaz',
        elevatorPreferred => 'Dikey geçişlerde asansör önceliklidir',
        accessible => 'Yalnızca tekerlekli sandalye uygun geçişler',
      };
}

/// Kat numarası → kullanıcı dostu ad.
String floorName(int levelNo) => switch (levelNo) {
      -3 => 'P1',
      -2 => 'Zemin Kat',
      -1 => '1. Kat',
      0 => '2. Kat',
      _ => 'Kat $levelNo',
    };

/// Kat sıralaması (üstten alta görüntüleme).
const List<int> floorDisplayOrder = [0, -1, -2, -3];

/// Modelleme sabitleri (graph_meta.json ile uyumlu).
class NavConstants {
  static const walkSpeedMps = 1.3;
  static const floorHeightM = 4.5;
  static const svgWidth = 3500.0;
  static const svgHeight = 1500.0;
}
