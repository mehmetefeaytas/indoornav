> **Not:** Bu dosya projenin ayrıntılı teknik notlarıdır. Güncel ve kısa tanıtım
> için kök dizindeki [README](../README.md) dosyasına bakınız.

# INDOORNAV — Metropol İstanbul Offline Indoor Navigation

Metropol İstanbul AVM (Ataşehir/İstanbul) için **tamamen offline** çalışan, graf
tabanlı (Dijkstra + A*) mobil iç mekân navigasyon uygulaması. Flutter + SQLite +
CustomPainter. Çalışma zamanında internet/API bağımlılığı yoktur — uçak modunda çalışır.

## Hızlı Başlangıç

```bash
flutter pub get
flutter test              # tüm test paketi (algoritma + DB + gerçek veri + widget)
flutter run               # cihazda/emülatörde çalıştır
flutter build apk --release   # yayın paketi (Android)
```

Gereksinimler: Flutter ≥ 3.44 · Android SDK (APK için) · Xcode (iOS için)

### ⚠️ Önemli: iCloud ve iOS derlemesi

Bu depo iCloud Drive üzerinde bulunuyorsa **iOS derlemesi `codesign` aşamasında başarısız olur**
(`resource fork, Finder information, or similar detritus not allowed`) — iCloud, derlenen
dosyalara eklediği genişletilmiş öznitelikler macOS imzalayıcısı tarafından reddedilir.
Android (APK) bu durumdan etkilenmez. Çözüm — iOS derlemesini iCloud dışında bir kopyada yapın:

```bash
rsync -a --exclude build --exclude .dart_tool --exclude .gradle \
  "<proje-yolu>/" /yerel/klasor/indoornav/     # iCloud dışı bir hedef
xattr -cr /yerel/klasor/indoornav/
cd /yerel/klasor/indoornav
flutter pub get && flutter build ios --release   # ✓ (test edildi: 18 MB Runner.app)
```

### iOS imzası ve TestFlight

- **Bundle kimliği:** `com.mehmetefeaytas.indoornav` — orijinal `com.indoornav.indoornav`
  kimliği Apple'da başka bir geliştiriciye ait olduğu için kaydedilemedi
  (App Store Connect 409: "not available").
- **Takım:** BZXS49579H · **Profil:** "IndoorNav App Store" (App Store Connect API ile
  oluşturuldu) · **Sertifika:** Apple Distribution (2027-06-12'ye dek geçerli).
- İmzalı IPA üretimi (iCloud dışı kopyada; Swift Package eklentileri imzalamadığı için
  Flutter yöntemi kullanılır — imzasız arşiv + export aşamasında imza):

```bash
cd ios
xcodebuild -workspace Runner.xcworkspace -scheme Runner -configuration Release \
  -destination 'generic/platform=iOS' -archivePath ../build/ios/archive/Runner.xcarchive \
  archive CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=''
xcodebuild -exportArchive -archivePath ../build/ios/archive/Runner.xcarchive \
  -exportOptionsPlist exportOptions.plist -exportPath ../build/ipa \
  -allowProvisioningUpdates \
  -authenticationKeyPath AuthKey.p8 -authenticationKeyID <KEY_ID> -authenticationKeyIssuerID <ISSUER_ID>
```

- TestFlight'a yükleme: `xcrun altool --upload-app -f IndoorNav.ipa --apiKey <KEY_ID> --apiIssuer <ISSUER_ID>`
  (`.p8` dosyası `~/private_keys/AuthKey_<KEY_ID>.p8` konumunda olmalıdır).
- App Store Connect'te uygulama kaydı ve TestFlight test grubu ayarları
  https://appstoreconnect.apple.com üzerinden yapılır.

#### TestFlight durumu

| Öğe | v1.0 | v1.2.0 (güncel) |
|---|---|---|
| App Store Connect uygulaması | IndoorNav · `6843043620` | aynı |
| Bundle ID | `com.mehmetefeaytas.indoornav` | aynı |
| SKU | `indoornav-ios-001` | aynı |
| Sürüm / yapı | `1.0.0` (build `1`) | **`1.2.0` (build `6`)** |
| `altool --validate-app` | ✅ | ✅ VERIFY SUCCEEDED |
| `altool --upload-app` | ✅ `c32a1684-…` | ✅ **`1a84f6c8-e1c7-4077-8d84-7c80625be7d0`** |
| IPA | 20,5 MB | **24,0 MB** (v1.2.0) |
| TestFlight grubu | IndoorNav Testflight (dahili) | aynı gruba eklendi |
| İhracat uyumluluğu | `ITSAppUsesNonExemptEncryption = false` | `Info.plist` içinde kalıcı |
| İmza | Apple Distribution (BZXS49579H) | doğrulandı · `codesign --verify` OK |

v1.2.0 sürümü iki yeni özellik getirir: **sesli yönlendirme** (cihaz TTS motoru,
çevrimdışı) ve **giriş/çıkış noktalarının başlangıç/hedef olarak seçilebilmesi**
(resmî kat planlarındaki giriş oklarından türetilen 8 nokta).

Not: `apps` kaydı API anahtarının rolünde izin olmadığı için App Store Connect
web arayüzünden oluşturuldu; sonraki yüklemeler API ile otomatikleştirilebilir.

Android uygulama kimliği (`com.indoornav.indoornav`) Apple'dan bağımsızdır ve
değiştirilmemiştir — Google Play paket kimliği olarak geçerlidir.

## Uygulama Akışı

1. **İlk açılış:** `assets/data/metropol_istanbul/*.json` → SQLite'a içe aktarılır
   (sonraki açılışlarda mevcut veritabanı korunur; sürüm değişirse yenilenir).
2. **Ana ekran (Keşfet):** Gradyan başlık, büyük arama çubuğu, başlangıç/hedef kartı
   (hedef için marka logosu), navigasyon tercihleri (en kısa / merdivensiz /
   asansör tercihli / erişilebilir), hızlı hizmet düğmeleri, **giriş/çıkış çipleri**,
   kategori ızgarası. Alt gezinme: **Keşfet · Harita · QR**.
3. **Arama:** SQLite üzerinden isim/kategori araması; sonuçlar marka logosu +
   kategori rozeti + kat bilgisiyle görsel kartlar hâlinde listelenir.
4. **Harita:** Resmî SVG kat planı üzerine **kategori renkli mağaza tabanları**,
   yakınlaşınca beliren **mağaza adı etiketleri**, hizmet ikonları, yürüyen merdiven
   rozetleri, ölçek çubuğu ve kuzey oku. Çift dokunuşla zoom, +/- ve "rotaya odaklan"
   düğmeleri, kullanıcı konumu nabzı, açılıp kapanabilen **3B perspektif** görünüm.
5. **Navigasyon:** Dijkstra (veya A*) rota + **adım adım (turn-by-turn)** mod —
   ilerleme çubuğu ve kalan mesafe/süre, büyük talimat kartı, Önceki/Sonraki,
   kameranın adım noktasına odaklanması, kat geçişinde otomatik kat değişimi,
   yürünen/kalan rota ayrımı ve varış kutlama ekranı. **Sesli yönlendirme:**
   cihazın kendi TTS motoru (iOS AVSpeechSynthesizer / Android TextToSpeech)
   adım metnini Türkçe okur; üst bardaki hoparlör düğmesiyle açılıp kapanır.
   Tamamen çevrimdışıdır (ağ isteği yok).
6. **QR:** `INDOORNAV:METROPOL:FLOOR_{X}:{KONUM_ID}` biçimli kod okunur → yerel
   veri tabanından eşleştirilir → başlangıç konumu atanır. Uygulama içinden her
   konum için baskıya uygun QR üretilebilir.
7. **Giriş/çıkış noktaları:** Resmî kat planlarındaki giriş oklarından türetilen
   8 nokta (P1 ×3, Zemin ×3, 1. Kat ×1, 2. Kat ×1) hem **başlangıç** hem **hedef**
   olarak seçilebilir — "girişten mağazaya" ve "mağazadan çıkışa" rotaları aynı
   motorla hesaplanır. Haritada yeşil kapı rozetiyle işaretlenir.

## Dokümantasyon

| Dosya | İçerik |
|---|---|
| `docs/research_report.md` | Aşama 1 araştırma raporu (kaynaklar, bulgular, eksikler) |
| `docs/data_sources.md` | Veri kaynakları kayıt defteri + hukuki notlar |
| `docs/data_collection_plan.md` | Aşama 2+ veri toplama/işleme planı, mimari |
| `docs/teslim/Indoornav_Final_Projesi_Cevap_Kagidi.docx` / `.pdf` | Final teslim dökümanı — 18 sayfa, Inter/Poppins gömülü |
| `docs/teslim/Indoornav_Final_Projesi_Sunum_241041103_MehmetEfeAytas.pptx` / `.pdf` | Final sunumu — 17 slayt, 16:9 |
| `docs/screenshots/` | Uygulamadan alınan 9 güncel ekran görüntüsü (v1.2.0) |
| `docs/builds/indoornav-1.2.0+6-release.apk` | Yayınlanan Android çıktısı (66 MB) |

## Veri Hattı (Pipeline)

```bash
# 1) Gateway sayfasını indir (ağ isteği; yalnızca veri güncellemesi için)
node tools/data_pipeline/fetch_gateway.mjs

# 2) Gömülü JSON'u ayrıştır → SVG kat planları + normalize veri seti (offline)
node tools/data_pipeline/extract_dataset.mjs

# 3) Bütünlük kontrolleri (PASS/FAIL)
node tools/data_pipeline/validate_dataset.mjs

# 4) (Aşama 2b) SP API rota örneklemesi → graf rekonstrüksiyonu
node tools/data_pipeline/sample_routes.mjs --full --run   # politeli, ≤200 sorgu, bir kerelik
node tools/data_pipeline/build_graph.mjs                  # graf + kalibrasyon üretir

# 4b) Giriş/çıkış noktaları (SVG'deki giriş oklarından, tamamen offline)
node tools/data_pipeline/extract_entrances.mjs

# 5) Görsel katman (ağ yalnızca bu adımda; çıktılar pakete gömülür)
node tools/data_pipeline/export_shapes.mjs                # SVG → mağaza poligonları
node tools/data_pipeline/download_logos.mjs [--force]     # 217 marka logosu → assets/logos/
```

Gereksinim: Node.js ≥ 18 (harici paket gerekmez).

## Veri Seti (tamamı gerçek, doğrulanmış kaynaklardan)

```
assets/
  maps/metropol_istanbul/   # 4 kat planı SVG (P1, Zemin, 1.KAT, 2.KAT — 3500×1500)
  data/metropol_istanbul/
    building.json           # bina, koordinat (40.994107, 29.122760), adres
    floors.json             # 4 kat (+ metre/SVG-birimi kalibrasyonu)
    categories.json         # 37 kategori
    places.json             # 205 mağaza + 12 hizmet
    locations.json          # 233 konum (normalize x/y 0–1, bbox, düğüm bağları)
    node_bindings.json      # 165 kaynak düğüm referansı
    graph_nodes.json        # 527 graf düğümü (koridor/kavşak/yürüyen merdiven/konum)
    graph_edges.json        # 572 kenar (koridor + dikey + kapı)
    entrances.json          # 8 giriş/çıkış (plandan türetildi, düğüm bağlı)
    graph_meta.json         # graf istatistikleri + kalibrasyon + varsayımlar
    dataset_metadata.json   # kaynak, sürüm, doğrulama durumları
    location_shapes.json    # 233 konum poligonu (mağaza taban dolgusu; SVG'den türetildi)
    logo_index.json         # placeId → gömülü marka logosu eşlemesi (217)
  logos/                    # 217 marka logosu (derleme zamanında indirildi, ~2 MB)
```

Kaynak: Metropol İstanbul resmî sitesinin harita altyapısı (Mallframe gateway) —
detaylar ve hukuki notlar `docs/data_sources.md` içinde. Graf, 204 gerçek rota
örneğinden yeniden inşa edildi; tek bağlantılı bileşen (527/527 düğüm).

## Görsel Katman ve Marka

| Öğe | Kaynak / üretim | Çıktı |
|---|---|---|
| Mağaza taban poligonları | `export_shapes.mjs` (resmî SVG'lerden) | `assets/data/metropol_istanbul/location_shapes.json` — 233 şekil |
| Marka logoları | `download_logos.mjs` (resmî `logoUrl`) | `assets/logos/` — 217 görsel, ~2 MB |
| Uygulama ikonu | `test/branding/render_icon_test.dart` (vektörel tasarım) | iOS AppIcon 15 boyut · Android mipmap 5 boyut · `assets/branding/` |

Ekran görüntüleri `docs/screenshots/` altındadır (ana ekran, harita 2B/3B, arama,
adım adım navigasyon). Üretmek için:

```bash
flutter test test/screenshots/render_screens_test.dart
```

## Mimari

```
lib/
  core/           constants · models · database (schema, import, repository)
  features/
    navigation/   algorithm (dijkstra, astar, priority_queue, route_builder)
    map/          svg_map_data (SVG çözümleyici) · location_shapes · map_palette
                  floor_map_painter · floor_map_view (zoom/3B/odak)
    navigation/   algorithm · models (route_models, step_controller) · navigation_screen
                  (adım adım mod, varış ekranı) · voice/voice_guide (TTS)
    search/       search_screen (logolu görsel kartlar)
    home/         home_screen (gradyan başlık, kategori ızgarası)
                  endpoint_picker (giriş/çıkış seçimi, uç nokta alt sayfası)
    shell/        app_shell (alt gezinme: Keşfet · Harita · QR)
    qr_scanner/   qr_scanner_screen · qr_code_sheet
  shared/         tema + ortak bileşenler
                  place_logo (logo + kategori avatarı) · pill_chip
                  branding/brand_icon (uygulama ikonu üreteci)
test/
  algorithm/      dijkstra, astar, performans (10.000 düğümlü grid dahil)
  database/       import, kalıcılık, repository, QR eşleştirme
  dataset/        gerçek veri seti senaryoları + giriş/çıkış doğrulaması
  map/            SVG çözümleyici + koordinat eşleme + poligon katmanı
  navigation/     adım adım kontrolcü (ilerleme, kalan mesafe, kat geçişi)
                  sesli yönlendirme metinleri (kısaltma açma, cümle kurma)
  shared/         logo indeksi + yedek davranışı
  qr/             QR format testleri
  widget_test.dart uçtan uca açılış (ffi SQLite + gerçek asset'ler)
```

## Bilinen Sınırlar (dürüstlük listesi)

- Kalibrasyon GLA temelli **tahmindir** (±%30) — saha ölçümüyle doğrulanmalı.
- Dikey geçişler yalnızca **yürüyen merdiven** verisi içerir (asansör/merdiven
  konumları kaynakta yok) → "erişilebilir" tercihi katlar arası rota bulamaz;
  bu davranış bilinçli ve belgelenmiştir (Aşama 7 saha çalışması gerekir).
- 70 konumun kapı bağlantısı "türetilmiş" (derived) olarak işaretlidir
  (en yakın koridor düğümüne geometrik bağlantı).
- Giriş/çıkış noktaları kat planındaki **giriş oklarından** türetilmiştir; kaynakta
  adları yazmadığı için “Zemin Kat Giriş/Çıkış 1” gibi kat + sıra ile adlandırılır
  (`verificationStatus: derived`). Sayı kaynağın çizdiği ok sayısıdır (8).
- Sesli yönlendirme cihazın TTS motorunu kullanır; cihazda Türkçe ses paketi yoksa
  telaffuz bozulabilir (uygulama çökmez, sessizce devam eder).
- QR kodlarının fiziksel yerleştirilmesi AVM yönetim iznine tabidir.
- Marka logoları harita sağlayıcısının resmî `logoUrl` alanından derleme zamanında
  indirilmiştir (telif sahiplerine aittir, yalnızca uygulama içi tanıtım amaçlıdır).
- 3B görünüm bir **perspektif eğimidir**, gerçek yükseklik/geometri modeli değildir.

## Durum

- [x] **Aşama 1** — Kaynak araştırması (3 doküman + ham veri arşivi)
- [x] **Aşama 2a** — Veri işleme hattı + normalize veri seti + doğrulama (PASS)
- [x] **Aşama 2b** — Graf rekonstrüksiyonu (204 rota örneği) + kalibrasyon
- [x] **Aşama 3** — Dijkstra + A* + öncelik kuyruğu + testler
- [x] **Aşama 4** — SQLite şeması + JSON import + kalıcılık
- [x] **Aşama 5** — Harita ekranı (SVG render + rota çizimi + etkileşim)
- [x] **Aşama 6** — Arama, navigasyon ekranı, QR (okuma + üretme)
- [x] **v1.1 — Görsel yenileme** — kategori renkli tabanlar, etiketler, adım adım
  navigasyon, 3B perspektif, marka logoları, yeni arayüz + alt gezinme
- [x] **v1.1.1 — Navigasyon okunabilirliği** — gerçek kullanıcı denetimiyle
  bulunan 8 kusurun düzeltilmesi (aşağıdaki "Kullanıcı Denetimi" tablosu)
- [x] **v1.1.2 — İkinci denetim** — ölçek plakası/güvenli alan çakışması ve 3B
  etiket örtüşmesi
- [x] **v1.1.3 — Üçüncü denetim** — “Kategoriler” başlığı ile seçenekler arasındaki
  fazla boşluk
- [x] **v1.2.0 — Sesli yönlendirme + giriş/çıkış uç noktaları** — TTS ile adım
  okuma, 8 giriş/çıkış noktası başlangıç/hedef olarak seçilebilir; TestFlight
  build 6 yayında
- [ ] **Aşama 7** — Saha doğrulaması (fiziksel ziyaret gerektirir)

## Kullanıcı Denetimi — v1.1.1'de Düzeltilen Kusurlar

Gerçek bir kullanıcının yapacağı gibi uygulama ekran ekran dolaşıldı; her kusur
veriyle veya piksel ölçümüyle doğrulandı, sonra düzeltildi.

| # | Kullanıcının gördüğü | Kök neden | Düzeltme |
|---|---|---|---|
| 1 | Harita aşırı yakın, mağaza adları rota üstüne biniyor | Etiketler zoom ile birlikte büyüyordu | Etiket/ikon/ölçek **ekran-sabit** katmana taşındı (`floor_map_overlay.dart`); rota koridoru çakışma filtresi |
| 2 | Navigasyonda harita ince şerit kalıyor | Odak kamerası uygulanmıyordu | Aktif nokta + kalan koridor kadraja alınıyor, ilk kare animasyonsuz |
| 3 | "65 m ilerleyin" adımında yolun devamı görünmüyor | Odak yalnızca 2 m'lik dönüş bandını kapsıyordu | Odak artık önümüzdeki ~73 m'lik koridoru kapsıyor (`_focusBounds`) |
| 4 | Geçilen yol yanlış yerde griye dönüyor, rota arkaya uzanıyor | **`routeFraction` tüm rotanın oranı**, tek katın değil | Geçilen kesim konumun kendisinden hesaplanıyor (`_splitAtPoint`) |
| 5 | "30 m ilerleyin" der demez "buradasın" hedefe atlıyor | Yürüme talimatı **bitiş** noktasını konum veriyordu | Talimat yürüyüşün **başlangıç** noktasını taşıyor (`walkStart`) |
| 6 | Navigasyonda "A" pini mağaza ikonlarının üstüne biniyor | Başlangıç işareti "buradasın" halkasıyla birlikte çiziliyordu | Navigasyonda başlangıç pini çizilmiyor (`showStartMarker`) |
| 7 | Ölçek çubuğu plan üzerinde okunmuyor; kuzey oku zoom düğmelerinin altında | Arka plansız çubuk + güvenli alan hesabı | Yarı saydam plaka + güvenli alana kırpma |
| 8 | Ana ekranda "Asansör terc…" kesik; aramada logolar boş kutu | Yatay chip şeridi taşıyordu; test önbelleği `cacheWidth` sarmalını ısıtmıyordu | Chip'ler `Wrap` ile sarıyor; test `ResizeImage` ile önbellek ısıtıyor |

Ek olarak: 2B harita artık gerçek harita davranışıyla **2× yakınlaştırılmış**
başlıyor (1× tam sığdırma 3.75:1 planda ~100 px'lik okunamaz şerit üretiyordu),
3B'de genişlik ekranın 1.65 katıyla sınırlandı, beyaz arka plan kutusu kaldırıldı.

Bu 5 davranış `test/navigation/navigation_layout_test.dart` ile kilitlendi
(matris ölçeği, odak yakınlaştırması, ilk adım metni, iPhone SE taşma kontrolü).

## İkinci Denetim — v1.1.2

| # | Kullanıcının gördüğü | Kök neden | Düzeltme |
|---|---|---|---|
| 9 | Ölçek çubuğunun üzerinde WC ikonu; “100 m” okunmuyor | Servis ikonları çizilirken ölçek plakasının kapladığı bölge ayrılmamıştı | Ölçek/kuzey bölgeleri işaretçilerden önce hesaplanıyor; bu bölgeye düşen ikon çizilmiyor (`_chrome`) |
| 10 | 3B’de mağaza adları üst üste biniyor | Perspektif eğimi dikey alanı `cos(tilt)` kadar sıkıştırıyor; etiket sayısı ve çakışma payı 2B ile aynıydı | 3B’de etiket üst sınırı 16, çakışma payı 5 px, kenara taşan etiket hiç basılmıyor |

## Üçüncü Denetim — v1.1.3

| # | Kullanıcının gördüğü | Kök neden | Düzeltme |
|---|---|---|---|
| 11 | Ana ekranda “Kategoriler” başlığı ile kategori kutuları arasında fazla boşluk | `SectionHeader` içindeki “Tümü” `TextButton`'u varsayılan 48 px dokunma yüksekliğiyle satırı şişiriyordu; başlık altı boşluk 12 px yerine ~22 px ölçüldü | Başlık satırı 32 px'e sabitlendi, buton `shrinkWrap` + 32 px minimum boyut; grid üstü boşluk 10 → 6 px |

## Doğrulama Özeti (7 Aralık 2026 · v1.2.0)

| Kanıt | Sonuç |
|---|---|
| `dart analyze` | ✅ No issues found |
| `flutter test` | ✅ **90/90 test geçti** (algoritma, DB, gerçek veri, SVG, poligon katmanı, adım kontrolcü, giriş/çıkış, sesli metin, logo, QR, widget, navigasyon yerleşimi) |
| `node tools/data_pipeline/export_shapes.mjs` | ✅ 233/233 konum poligonu (eksik 0) |
| `node tools/data_pipeline/download_logos.mjs` | ✅ 217/217 logo indirildi (başarısız 0, ~2 MB) |
| `node tools/data_pipeline/extract_entrances.mjs` | ✅ 8 giriş/çıkış (P1 3, Zemin 3, 1. Kat 1, 2. Kat 1) → `entrances.json` |
| `flutter test test/branding/render_icon_test.dart` | ✅ 22 ikon dosyası (iOS AppIcon 15 + Android mipmap 5 + ana logo + header markası) |
| `flutter test test/screenshots/render_screens_test.dart` | ✅ 9 ekran görüntüsü → `docs/screenshots/` |
| `flutter build apk --release` | ✅ 66 MB (v1.2.0+6) → `docs/builds/indoornav-1.2.0+6-release.apk` |
| `node tools/data_pipeline/validate_dataset.mjs` | ✅ 38 kontrol PASS (veri seti resmî siteyle çapraz) |
| `altool --validate-app` / `--upload-app` | ✅ VERIFY + UPLOAD SUCCEEDED · Delivery **`1a84f6c8-e1c7-4077-8d84-7c80625be7d0`** |
| TestFlight (build 6) | ✅ `VERIFY SUCCEEDED` → `UPLOAD SUCCEEDED` · dahili grup (IndoorNav Testflight) |
| iOS imzalı IPA (v1.2.0) | ✅ 24,0 MB · Apple Distribution (BZXS49579H) · `codesign --verify` OK |
| Delivery UUID (build 6) | `1a84f6c8-e1c7-4077-8d84-7c80625be7d0` |
| Performans | Gerçek graf (527 düğüm) < 50 ms · 10.000 düğümlü grid 11 ms · A* 199 ziyaret vs Dijkstra 10.000 |
| Offline | Çalışma zamanında sıfır ağ isteği (tüm veri asset + SQLite) |

Temel prensip: **GERÇEK VERİ + DOĞRU GRAF + ÇALIŞAN OFFLINE NAVİGASYON.**
Kaynağı doğrulanamayan hiçbir veri veri setine girmez.

---

## Lisans

Bu depo üç katmanlı lisans kullanır: kod **PolyForm Noncommercial 1.0.0**,
dokümanlar **CC BY-NC-SA 4.0**, üçüncü kişi varlıkları hak sahiplerine aittir.
Ayrıntı: [LICENSE](../LICENSE) · [NOTICE](../NOTICE.md) · [ASSETS](../ASSETS.md)

Bu bir **ders projesidir** (YAZ305 Mobil Yazılım Geliştirme) — ticari kullanım
için lisanslanmamıştır.
