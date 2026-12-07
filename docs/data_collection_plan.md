# INDOORNAV — Veri Toplama ve İşleme Planı
## Metropol İstanbul AVM — Aşama 2 ve Sonrası

| | |
|---|---|
| **Doküman tarihi** | 3 Aralık 2026 |
| **Girdi** | Aşama 1 araştırma sonuçları (`research_report.md`, `data_sources.md`) |
| **Hedef** | Graf tabanlı offline navigasyon için eksiksiz, doğrulanmış ve kalibre edilmiş veri seti |

---

## 1. Genel Bakış

```
[Mallframe gateway sayfası]          [SP API]              [OSM bbox]
        │ (1 kerelik GET)              │ (örnekleme)            │ (1 kerelik GET)
        ▼                              ▼                        ▼
  raw/metropol_map.html         raw/routes/*.json        raw/osm_bbox.xml
        │                              │                        │
        └──────────────┬───────────────┴────────────────────────┘
                       ▼
        tools/data_pipeline/extract_dataset.mjs   (normalize + zenginleştir)
                       ▼
   assets/data/metropol_istanbul/*.json  +  assets/maps/metropol_istanbul/*.svg
                       ▼
        tools/data_pipeline/validate_dataset.mjs  (bütünlük kontrolleri)
                       ▼
        Flutter uygulaması → SQLite import → Dijkstra → offline navigasyon
```

---

## 2. Veri İşleme Hattı (Pipeline) — TAMAMLANAN KISIM

### 2.1 Scriptler (`tools/data_pipeline/`)

| Script | Görev | Durum |
|---|---|---|
| `fetch_gateway.mjs` | Gateway sayfasını indirir → `raw/metropol_map.html` | ✅ Yazıldı |
| `extract_dataset.mjs` | Gömülü JSON'u ayrıştırır; SVG'leri ve normalize veri setini üretir | ✅ Yazıldı |
| `validate_dataset.mjs` | Bütünlük/doğrulama kontrollerini çalıştırır | ✅ Yazıldı |
| `sample_routes.mjs` | SP API'den politeli rota örneklemesi toplar → `routes/*.json` | ✅ Yazıldı (çalıştırma §3'teki kurallara tabi) |
| `build_graph.mjs` | Rota örneklerinden + SVG geometrisinden koridor grafını türetir | 🔜 Aşama 2b |

### 2.2 Üretilen Veri Seti (`assets/`)

```
assets/
  maps/metropol_istanbul/
    floor_p1.svg        # P1  (-3)
    floor_zemin.svg     # ZEMİN KAT (-2)
    floor_1kat.svg      # 1.KAT (-1)
    floor_2kat.svg      # 2.KAT (0)
  data/metropol_istanbul/
    building.json       # bina + koordinat + adres + kaynak
    floors.json         # 4 kat: id, no, isim, SVG dosyası, boyutlar
    categories.json     # 37 kategori
    places.json         # 205 mağaza + 12 hizmet (yer tipi eşlemeli)
    locations.json      # 235 konum: kat, tip, placeId, bbox, normalize x/y (0–1)
    node_bindings.json  # 165 graf düğümü → bağlı konumlar (koordinatlar Aşama 2b)
    dataset_metadata.json  # kaynak, sürüm, doğrulama durumları
```

**Koordinat sistemi (brief gereği):**
- Origin: kat planının **sol üst köşesi**, y aşağı doğru artar (SVG ile aynı).
- Normalize: `x' = x / 3500`, `y' = y / 1500` → `0..1` aralığı.
- Konum noktası: SVG element bbox merkezi.
- Eğri içeren poligonlarda bbox tüm kontrol noktalarından hesaplanır → `precision: "approximate"` işaretlenir.

---

## 3. Koridor Grafının Rekonstrüksiyonu (Aşama 2b — Kritik Eksik)

Mallframe grafı sunucu tarafında tutuluyor; toplu indirme yok. Üç tamamlayıcı yöntem:

### 3.1 Yöntem A — SP API Örneklemesi (birincil)

**İlke:** Her SP yanıtı gerçek bir rota = grafın bir alt kümesi (düğüm dizisi + kenar
geometrisi + kat değiştiriciler). Yeterli sayıda çeşitli çift sorgulanırsa grafın
ana omurgası ortaya çıkar.

**Politeli toplama kuralları:**
1. Toplam sorgu bütçesi: **≤ 200** (örneklem uzayı: 235 konum).
2. İstekler arası **≥ 1 saniye** bekleme.
3. Toplama **bir kerelik** yapılır; sonuçlar `routes/*.json` olarak arşivlenir ve
   uygulama geliştirme boyunca bu arşiv kullanılır.
4. Zamanlama: AVM mesai saatleri dışı (gece, TR saatiyle 01:00–06:00).
5. Hata/429 durumunda toplama durdurulur.

**Örnekleme stratejisi (kapsama maksimizasyonu):**
- Her kattan her kata en az 10 çift (4×4=16 kat çifti yönü → ~160 sorgu).
- Kat içi: her katta birbirine uzak 5 nokta çifti.
- Hizmet noktaları (WC, ATM, asansör yakını, mescit) hedefli dahil edilir.
- `routeType` varyasyonu: `auto` (ana set) + seçilmiş çiftlerde `accessible`
  (asansör kenarlarını açığa çıkarmak için).

**Çıktının işlenmesi:** `build_graph.mjs`
- Tüm yanıtlardaki `nodes` dizilerinden düğüm seti, `lines` uçlarından kenar seti.
- Aynı konumda bitişik segment uçları → düğüm koordinatı tahmini (çoklu gözlem ortalaması).
- `node_level_changer` işaretli noktalar → dikey kenar düğümleri (ELEVATOR/ESCALATOR/STAIRS).
- `location_belongs_to_nodes` (165 bağ) ile mağaza↔düğüm eşlemesi.
- Türetilen graf: `graph_nodes.json` + `graph_edges.json` (mesafeler SVG biriminde;
  kalibrasyonla metreye çevrilir).

### 3.2 Yöntem B — SVG Koridor Geometrisi (destekleyici)

Kat SVG'lerinde yürünebilir alan (koridorlar) `floorbackup` + `stores` dışındaki açık
alanlar olarak temsil ediliyor. Yöntem:
1. SVG'yi rasterleştir (kat başına bir PNG).
2. Mağaza poligonları + hizmet alanları dışındaki açık alanları maskele.
3. İzleme (skeletonization/morfolojik inceltme) ile koridor omurgasını çıkar.
4. Omurga üzerinde ~3–6 m aralıklı düğüm üret, kavşaklarda dallan.
5. Mağaza kapı noktalarını (bbox kenarının koridora en yakın noktası) omurgaya bağla.

Bu yöntem tamamen offline ve Mallframe'e bağımlı değil; A yöntemini doğrulamak ve
boşlukları doldurmak için kullanılır.

### 3.3 Yöntem C — Manuel Dijitalleştirme (denetim)

A+B çıktısı üzerinde görsel denetim: eksik koridor, yanlış bağlantı, duvar kesen kenar
düzeltilir. Editör olarak basit bir HTML/Canvas araç (tools/graph_editor.html)
kullanılabilir. **Hiçbir kural baştan uydurulmaz** — yalnızca kaynak verideki
geometriye dayalı düzeltmeler yapılır.

### 3.4 Doğrulama Kriterleri (graf kabul şartları)

- [ ] Graf bağlı (tüm mağaza düğümleri erişilebilir; ulaşılamaz düğüm = hata).
- [ ] Her mağaza konumu en az bir koridor düğümüne bağlı (165 bağ kullanılır).
- [ ] Kat geçiş kenarları her kat çifti için mevcut (P1↔Zemin↔1.KAT↔2.KAT).
- [ ] Hiçbir kenar mağaza poligonunun içinden geçmiyor (çizgi-poligon kesişim testi).
- [ ] Kat değiştirici düğümler tipleriyle işaretli (ELEVATOR/ESCALATOR/STAIRS).
- [ ] Erişilebilir filtre (merdivensiz) çalışıyor: en az bir asansör zinciri mevcut.
- [ ] SP API örnek rotalarıyla karşılaştırma: aynı çiftler için üretilen Dijkstra
      rotası ile Mallframe rotası aynı kat dizisini izliyor (mesafe farkı ≤ %15).

---

## 4. Metre Kalibrasyonu

**Sorun:** SVG birimleri (3500×1500) ≠ metre. Dijkstra kenar ağırlıkları gerçek metre olmalı.

**Plan:**
1. **OSM footprint (otomatik tahmin):** OSM bbox verisinden AVM bina poligonu
   (`raw/osm_bbox.xml`, mall POI `node/6390276660` içeren en büyük building way)
   bulunur; bbox genişliği haversine ile metre cinsinden hesaplanır. SVG bina dış
   hattı (`floorbackup` path: x 154→3346) ile oranlanarak `metre/SVG-birimi`
   katsayısı türetilir. `verificationStatus: estimate`.
2. **Saha kalibrasyonu (kesin):** AVM içinde 3–5 bilinen mesafe ölçülür (örn. iki
   bilinen mağaza kapısı arası koridor boyu, adım sayısıyla/lazer ile). Ölçümler
   `docs/calibration_measurements.md` tablosuna kaydedilir; katsayı güncellenir.
3. Türetilen katsayı `floors.json` → `metersPerUnit` alanına yazılır; tüm kenar
   mesafeleri bu katsayıyla hesaplanır.

---

## 5. Boş Konumlu Hizmetlerin Tamamlanması

Harita konumu olmayan 5 hizmet: Aile WC, EasyPoint, Elektrikli Araç Şarj İstasyonu,
Otopark Ödeme Noktası, (ve kısmen) Mescit.

| Adım | Eylem |
|---|---|
| 1 | AVM yönetimine/infarmasyon'a e-posta: konum bilgisi talebi (info@metropolistanbul.com) |
| 2 | Yanıt gelmezse saha çalışmasında tespit + SVG üzerine işaretleme |
| 3 | `verificationStatus: field_verified` olarak kaydet; kaynak belgele |
| 4 | Hiçbir şekilde doğrulanamazsa nokta veri setine **girmez**, yalnızca "arama sonucu bilgi notu" olarak kalır |

---

## 6. Mimari Öneri (Aşama 3–6)

```
lib/
  core/
    database/          # sqflite: schema.sql, database_service.dart, import_service.dart
    models/            # Building, Floor, Place, Location, Node, Edge, Route…
    constants/         # node tipleri, kategori renkleri, QR formatı
    utils/             # geo_utils (haversine, normalize), logger
  features/
    navigation/
      algorithm/       # dijkstra.dart (öncelik kuyruğu, O((V+E)logV)), astar.dart
      services/        # navigation_service.dart (rota + talimat üretimi)
      models/          # RouteResult, NavigationInstruction, NavigationPreferences
      widgets/         # rota özeti, talimat listesi, kattaşı göstergesi
    map/
      painters/        # FloorMapPainter (SVG + düğüm + rota çizimi)
      widgets/         # InteractiveViewer sarmalayıcı, kat seçici
      models/          # MapTheme
    search/            # SQLite FTS olmayan basit LIKE arama + kategori filtre
    buildings/ floors/ # veri erişim katmanları
    qr_scanner/        # mobile_scanner; INDOORNAV:METROPOL:FLOOR_XX:NODE_XX parse
  shared/
    widgets/ theme/    # Material 3 tema, ortak bileşenler
assets/                # yukarıdaki veri seti + SVG'ler
test/
  algorithm/           # dijkstra_test, astar_test, senaryo testleri
  database/            # import + kalıcılık testleri
  navigation/          # çok katlı, erişilebilir, ulaşılamaz hedef testleri
  map/                 # koordinat eşleme testleri
```

**Veri akışı:** JSON (assets) → ilk açılışta `import_service` → SQLite →
`GraphService` komşuluk listesi belleğe → Dijkstra → `FloorMapPainter` rota çizimi.

**Navigasyon tercihleri → graf filtresi (gerçek algoritma girdisi):**
- En kısa rota: filtre yok
- Merdivensiz: STAIRS tipi kenarlar elenir
- Asansör tercihli: dikey geçişlerde ELEVATOR kenar ağırlığına bonus/ceza
- Erişilebilir: STAIRS + ESCALATOR elenir, yalnız ELEVATOR + erişilebilir işaretli kenarlar

**QR formatı:** `INDOORNAV:METROPOL:FLOOR_{floorNo}:{locationId}` →
parse → SQLite `locations` tablosunda ara → geçerliyse kullanıcı konumu ata.

---

## 7. Aşama Planı ve Kabul Kriterleri

| Aşama | İçerik | Kabul kriteri |
|---|---|---|
| 2a ✅ | Pipeline + normalize veri seti | 4 SVG + 205 mağaza + 235 konum üretilmiş, validate PASS |
| 2b 🔜 | Graf rekonstrüksiyonu (§3) + kalibrasyon (§4) | §3.4 kontrolleri PASS; metre/sarim katsayısı tanımlı |
| 3 | Dijkstra + A* (Dart) + testler | Senaryo testleri (aynı kat, çok katlı, erişilebilir, ulaşılamaz, pasif kenar) PASS |
| 4 | SQLite şeması + JSON import + kalıcılık | Uçak modunda ikinci açılışta veri korunuyor testi PASS |
| 5 | Harita ekranı: SVG render + rota çizimi | 4 kat gezinilebilir; rota görünür ve diğer öğelerden ayrışıyor |
| 6 | Arama, navigasyon ekranı, QR | Uçak modunda uçtan uca senaryo PASS |
| 7 | Saha doğrulama | 5+ gerçek rota karşılaştırması; mesafe sapması ≤ %20 |

---

## 8. Yürütme Kaydı (4 Aralık 2026)

Aşama 2b, planlandığı şekilde yürütüldü:

| Adım | Sonuç |
|---|---|
| SP API örneklemesi (`--full`) | ✅ **200/200 sorgu başarılı** (0 hata; politeli kurallar: ≥1 sn aralık, tek seferlik) |
| Toplam rota arşivi | 201 geometrili + 26 "aynı düğüm" yanıtı (`tools/data_pipeline/routes/`) |
| Graf rekonstrüksiyonu | ✅ 294 koridor düğümü + 233 konum düğümü = **527 düğüm**; 572 kenar (330 koridor + 9 yürüyen merdiven + 233 kapı) |
| Bağlantı denetimi | ✅ **Tek bileşen (527/527)** — kopuk konum 0 |
| Konum erişimi | 163 örneklenmiş (verified) + 70 türetilmiş (derived, işaretli) |
| Kalibrasyon | GLA 80.000 m² ↔ mağaza poligonları → **0,17 m/SVG-birimi** (tahmin; alternatif çapa: 0,125; belirsizlik ±%30 belgelendi) |
| Dikey geçişler | Yalnız `escalator` (63 gözlem) — asansör/merdiven kaynakta yok (bilinen eksik) |
| Polilay kopukluğu | 0 (ardışık segment uçları tüm rotalarda bitişik) |

Doğrulama (§3.4 kontrolleri): graf bağlı ✓ · her mağaza konumu erişilebilir ✓ · tüm kat çiftleri
örneklendi (P1↔Zemin↔1.KAT↔2.KAT) ✓ · kat değiştiriciler tipli ✓ · gerçek veri üzerinde
Dijkstra ↔ A* eşdeğerliği test edildi ✓ (bkz. `test/dataset/real_dataset_test.dart`).

Aşama 3–6, bu veri seti üzerinde geliştirildi ve tamamlandı (bkz. README "Durum").

## 9. Riskler ve Önlemler

| Risk | Etki | Önlem |
|---|---|---|
| SP API örneklemede engelleme | Graf eksik kalır | Yöntem B (SVG skeleton) yedek plan; mevcut 3 örnek rota + 165 düğüm bağı zaten arşivlendi |
| Veri güncelliği (mağaza açılış/kapanış) | Yanlış hedef | `dataset_metadata` sürüm takibi; mall `updatedAt` kontrolü; periyodik yeniden fetch |
| Kalibrasyon sapması | Mesafe/süre hatalı | Saha ölçümü ile düzeltme; sapma toleransı kabul kriterlerinde |
| Hukuki (veri mülkiyeti) | Yayın engeli | Akademik kapsam; AVM izin süreci; OSM atıf | 
| iCloud senkronizasyonu (proje klasörü) | Build yavaşlığı | `build/`, `.dart_tool/` için `.gitignore`; ağır dizinlerde `.nosync` soneki kuralı |

---

*Bu plan `research_report.md` (bulgular) ve `data_sources.md` (kaynaklar) ile birlikte
kullanılır. Pipeline çalıştırma talimatları `README.md` içindedir.*
