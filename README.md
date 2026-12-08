# 🧭 INDOORNAV

**Metropol İstanbul AVM için tamamen çevrimdışı, graf tabanlı iç mekân navigasyon uygulaması.**

Gerçek bina planı → gerçek graf → Dijkstra/A* ile en kısa yol → adım adım **sesli** yönlendirme.
Uçak modunda çalışır: çalışma zamanında **tek bir ağ isteği yoktur**.

[![Flutter](https://img.shields.io/badge/Flutter-3.44-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.12-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Tests](https://img.shields.io/badge/tests-99%2F99%20passing-2ea44f)](#-kalite-güvencesi)
[![Platform](https://img.shields.io/badge/platform-Android%20%7C%20iOS-3DDC84?logo=android&logoColor=white)](#-indirme)
[![Offline](https://img.shields.io/badge/runtime%20network-zero%20requests-1B9C4B)](#-neden-çevrimdışı)
[![License](https://img.shields.io/badge/license-PolyForm%20Noncommercial-orange)](LICENSE)
[![Release](https://img.shields.io/badge/release-v1.2.3-062A6B)](https://github.com/mehmetefeaytas/indoornav/releases)

<p align="center">
  <img src="docs/screenshots/01_home.png" width="200" alt="Keşfet ekranı" />
  <img src="docs/screenshots/02_map_2d.png" width="200" alt="Harita 2B" />
  <img src="docs/screenshots/05_nav_step1.png" width="200" alt="Adım adım navigasyon" />
  <img src="docs/screenshots/08_entrance_route.png" width="200" alt="Girişten mağazaya rota" />
</p>

---

## ⬇️ İndirme

| | |
|---|---|
| **Android APK** | [**indoornav-1.2.3.apk**](https://github.com/mehmetefeaytas/indoornav/releases/latest/download/indoornav-1.2.3.apk) — 66 MB · Android 7.0+ (API 24) |
| **Tüm sürümler** | [Releases](https://github.com/mehmetefeaytas/indoornav/releases) |
| **iOS** | TestFlight (dahili grup) — sürüm 1.2.3, build 10 · `IN_BETA_TESTING`. Kaynak koddan derlenebilir; bkz. [iOS derlemesi](#ios-derlemesi) |
| **Belgeler** | [Proje raporu (PDF)](docs/teslim/Indoornav_Final_Projesi_Cevap_Kagidi.pdf) · [Sunum](docs/teslim/Indoornav_Final_Projesi_Sunum_241041103_MehmetEfeAytas.pdf) |

<p align="center">
  <a href="https://github.com/mehmetefeaytas/indoornav/releases/latest/download/indoornav-1.2.3.apk">
    <img src="docs/github/apk_qr.png" width="190" alt="APK indirme QR kodu" />
  </a>
  <br />
  <sub><b>Telefonla okut → APK indir</b><br />veya <a href="https://github.com/mehmetefeaytas/indoornav/releases/latest/download/indoornav-1.2.3.apk">bağlantıya dokun</a></sub>
</p>

> APK, hobi geliştirme anahtarıyla imzalanmıştır (Play Store dağıtımı için kendi
> keystore'unuzla yeniden imzalayın). Kurulumda "bilinmeyen kaynaklara izin ver" gerekir.

---

## ✨ Ne yapıyor?

Dört katlı gerçek bir AVM'de (P1 · Zemin · 1. Kat · 2. Kat), 527 düğümlü ve 572
kenarlı bir graf üzerinde:

- **En kısa yolu hesaplar** — kendi yazılmış Dijkstra (ikili yığın öncelik kuyruğu) ve karşılaştırma için A*.
- **Adım adım yönlendirir** — "65 m ilerleyin, sonra sağa dönün" biçiminde 17–23 adımlık talimatlar.
- **Sesli okur** — her adım cihazın TTS motoruyla Türkçe; başlangıç özeti, adım geçişi ve varış duyurusu.
- **Giriş/çıkıştan rota kurar** — resmî kat planındaki giriş oklarından çıkarılan 8 nokta başlangıç **veya** hedef olabilir.
- **Dört rota tercihi sunar** — en kısa / merdivensiz / asansör tercihli / erişilebilir.
- **QR ile konum alır** — `INDOORNAV:METROPOL:FLOOR_{kat}:{konumId}` kodunu okutur; 233 konum için QR üretir.
- **2B ve 3B çizer** — resmî SVG kat planı, kategori renkli mağaza tabanları, ekran-sabit etiketler.

<p align="center">
  <img src="docs/screenshots/03_map_3d.png" width="196" alt="3B perspektif" />
  <img src="docs/screenshots/04_search.png" width="196" alt="Arama" />
  <img src="docs/screenshots/07_entrance_picker.png" width="196" alt="Giriş/çıkış şeridi" />
  <img src="docs/screenshots/09_entrance_picker_sheet.png" width="196" alt="Giriş seçimi" />
</p>

---

## 🧠 Nasıl çalışıyor?

```
Resmî kat planı SVG  ─┐
Mağaza/hizmet verisi ─┼─►  normalize veri seti (JSON)  ─►  SQLite  ─►  NavGraph (bellekte)
204 gerçek rota örneği┘                                      │
                                                             ▼
                                   Dijkstra / A*  ─►  RouteResult  ─►  talimatlar
                                                             │            │
                                                    CustomPainter      TTS (sesli)
```

1. **Veri** — AVM'nin resmî harita servisinden (Mallframe gateway) kat planları ve
   217 mağaza/hizmet konumu alındı, site ile çapraz doğrulandı.
2. **Graf** — 204 gerçek rota örneğinden koridor iskeleti yeniden inşa edildi:
   **527 düğüm, 572 kenar**, tek bağlantılı bileşen (kopuk parça yok).
3. **Depo** — İlk açılışta 15 JSON dosyası tek transaction ile SQLite'a aktarılır
   (`buildings, floors, nodes, edges, places, qr_locations, entrances, …`).
4. **Rota** — Tercihe göre kenar ağırlıkları filtrelenir; Dijkstra gerçek grafta **2 ms**.
5. **Anlatım** — Düğüm dizisi yürünebilir talimatlara çevrilir; ekran ve ses aynı metni kullanır.

### Algoritma notları

| | Gerçek graf (527 düğüm) | Sentetik 100×100 ızgara (10.000 düğüm) |
|---|---|---|
| Dijkstra | **2 ms** | 11 ms · 10.000 ziyaret |
| A* | — | **0 ms** · 199 ziyaret |

Öncelik kuyruğu sıfırdan yazıldı (ikili yığın); hazır paket kullanılmadı.
Aynı rotada A*, Dijkstra'nın ziyaret ettiği düğümlerin ~%2'siyle sonuca ulaşıyor.

---

## 🗣️ Sesli yönlendirme

- Cihazın kendi motoru: **iOS AVSpeechSynthesizer** / **Android TextToSpeech**, `tr-TR`.
- Ağ isteği yok; ses paketi cihazda yoksa uygulama sessizce devam eder (çökmez).
- Kısaltmalar sese göre açılır: `30 m` → "30 metre", `4 dk` → "4 dakika", `343,8 m` → "344 metre".
- Adım geçişinde önceki cümle kesilir; üst bardaki hoparlör düğmesi sesi anında kapatır.

## 🚪 Giriş / çıkış noktaları

- Resmî kat planlarındaki **giriş okları** (chevron) tespit edilip aynı kattaki en yakın
  yürünebilir düğüme bağlandı → `entrances.json`.
- **8 nokta:** P1 ×3 · Zemin ×3 · 1. Kat ×1 · 2. Kat ×1.
- Her nokta hem **başlangıç** hem **hedef**; "girişten mağazaya" ve "mağazadan çıkışa"
  rotaları aynı motorla hesaplanır.
- Kaynak bu noktaların adını yazmadığı için adlar "kat + sıra" biçiminde üretildi ve
  `verificationStatus: "derived"` olarak işaretlendi — uydurulmadı, türetildi.

---

## 🚀 Hızlı başlangıç

```bash
git clone https://github.com/mehmetefeaytas/indoornav.git
cd indoornav
flutter pub get
flutter test                 # 99 test
flutter run                  # cihaz / emülatör
flutter build apk --release  # çıktı: build/app/outputs/flutter-apk/app-release.apk
```

**Gereksinimler:** Flutter ≥ 3.44 · Dart ≥ 3.12 · Android SDK 36 (APK) · Xcode 16 (iOS)

### Veri hattı (yalnızca veri güncellenecekse, Node ≥ 18)

```bash
node tools/data_pipeline/fetch_gateway.mjs        # ağ: resmî harita sayfası
node tools/data_pipeline/extract_dataset.mjs      # SVG + normalize JSON
node tools/data_pipeline/validate_dataset.mjs     # 38 bütünlük kontrolü
node tools/data_pipeline/extract_entrances.mjs    # giriş/çıkış noktaları (offline)
node tools/data_pipeline/export_shapes.mjs        # mağaza poligonları
node tools/data_pipeline/download_logos.mjs       # 217 marka logosu
```

### iOS derlemesi

Proje iCloud Drive içindeyse `codesign` genişletilmiş öznitelikler yüzünden başarısız
olabilir. iCloud dışına kopyalayıp `xattr -cr .` çalıştırın; ayrıntı
[docs/PROJE_NOTLARI.md](docs/PROJE_NOTLARI.md).

---

## 🧱 Mimari

```
lib/
├── core/
│   ├── constants/        sabitler, NodeType / PlaceType / RoutePreference
│   ├── models/           Building, Floor, Place, GraphNode, GraphEdge, Entrance
│   └── database/         şema · import (tek transaction) · repository
├── features/
│   ├── navigation/
│   │   ├── algorithm/    dijkstra · astar · priority_queue · route_builder
│   │   ├── models/       route_models · step_controller
│   │   ├── voice/        voice_guide (TTS + Türkçe metin kuralları)
│   │   └── navigation_screen.dart
│   ├── map/              svg_map_data · floor_map_painter · floor_map_overlay
│   ├── home/             home_screen · endpoint_picker
│   ├── search/ · qr_scanner/ · shell/
└── shared/               tema · logo · pill chip · ikon üreteci

test/
├── algorithm/            11 Dijkstra · 3 A* · 3 performans
├── dataset/              10 gerçek veri · 5 giriş/çıkış
├── navigation/           8 adım kontrolcü · 3 yerleşim · 11 sesli metin
├── database/ · map/ · qr/ · shared/ · screenshots/
```

---

## 🗂️ Veri seti

| Varlık | Adet | Kaynak |
|---|---|---|
| Kat planı (SVG) | 4 | Resmî harita servisi · 3500×1500 |
| Mağaza / hizmet | 217 | Resmî site + harita servisi (çapraz doğrulanmış) |
| Konum poligonu | 233 | SVG'den türetildi (`export_shapes.mjs`) |
| Graf düğümü / kenarı | 527 / 572 | 204 gerçek rota örneğinden rekonstrüksiyon |
| Giriş / çıkış | 8 | Kat planı giriş okları (`extract_entrances.mjs`) |
| Marka logosu | 217 | Sağlayıcının resmî `logoUrl` alanı, derleme zamanında |

**Temel prensip:** kaynağı doğrulanamayan hiçbir veri veri setine girmez. Eksik olan
uydurulmak yerine "bilinen sınırlar" bölümünde yazılır.

---

## 🔒 Neden çevrimdışı?

AVM içinde GPS çalışmaz, mobil veri çekmez. Bu yüzden tüm planlar, graf, SQLite
veritabanı ve logolar **paketin içine gömülüdür**. Uygulama açıldıktan sonra hiçbir
istek yapmaz; ağ yalnızca veri hattında (geliştirme sırasında) kullanılır.

---

## ✅ Kalite güvencesi

| Kanıt | Sonuç |
|---|---|
| `dart analyze` | No issues found |
| `flutter test` | **99/99** (algoritma, DB, gerçek veri, SVG, poligon, adım, giriş, ses, QR, widget) |
| `validate_dataset.mjs` | 38 kontrol · 0 başarısız |
| Gerçek rota örneği | Adidas → 1401 Coffee · 343,8 m · 4 dk 36 sn · 17 adım |
| Dört kat | P1 → 2. Kat · 223,5 m · 21 adım · 1 dikey geçiş |
| APK | 66 MB · `versionCode 10` · `versionName 1.2.3` · Android 7.0+ |

**1.2.2'de düzeltilen açılış hatası:** 1.2.1'de bazı cihazlarda uygulama açılışta
sonsuz yükleme ekranında kalıyordu. İki neden vardı ve ikisi de regresyon testiyle
kilitlendi: (1) alt sekmeli kabuk, veri hazır olmadan harita ekranını kuruyor ve boş
kat listesinde `floors.first` çöküyordu — artık veri gelene kadar iskelet gösterilir;
(2) 1.2.0 → 1.2.1 yükseltmesinde `entrances` tablosu boşken tablolar temizlenmeden
yeniden içe aktarma deneniyor ve `UNIQUE constraint failed` alınıyordu — artık içe
aktarmadan önce tablolar boşaltılır. İlgili testler:
`test/map/map_screen_before_data_test.dart`, `test/database/upgrade_v1_to_v2_test.dart`.

**1.2.3'te düzeltilen harita dokunuşu:** Mağaza kutularına (haritadaki renkli
dikdörtgenler) dokununca açılan konum yanlış yere düşüyordu. İki neden vardı:
(1) `GestureDetector.localPosition` zaten `InteractiveViewer` tarafından çocuk
uzayına dönüştürülmüş olduğu hâlde üzerine `_controller` bir kez daha uygulanıyor,
yakınlaştırılmış haritada dokunuş kayıyordu; (2) isabet testi yalnızca konum
düğümüne 70 birim yakınlık arıyordu, büyük mağazaların ortasına dokunmak hiçbir şey
açmıyordu. Artık taban poligonu (kutu) doğrudan isabet testinden geçer, ıskalayan
dokunuşlar için 40 birimlik dokunma payı vardır. `test/map/tap_accuracy_test.dart`
poligon merkezine dokunup **aynı** mağazanın açıldığını doğrular (8/8).
Ayrıca "Kategoriler" başlığı ile kutular arasındaki boşluk kaldırıldı
(`GridView`'ün ambient `MediaQuery` padding'i sıfırlandı).

Ekran görüntüleri otomatik üretilir (`flutter test test/screenshots/render_screens_test.dart`),
yani README'deki görseller her zaman güncel koddan gelir.

---

## ⚠️ Bilinen sınırlar (dürüstlük listesi)

- **Ölçek ±%30 tahmin** — AVM şematik harita yayımlıyor; mesafe/süre sahada kalibre edilmeli.
- **Asansör konumu yok** — kaynakta yalnızca 13 yürüyen merdiven var; "erişilebilir"
  tercihi katlar arası rota bulamaz. Bu davranış bilinçli.
- **70 kapı bağlantısı türetilmiş** — en yakın koridor düğümüne geometrik bağlandı, işaretli.
- **Giriş adları türetilmiş** — kaynak giriş okunu çiziyor, adını yazmıyor.
- **3B** bir perspektif eğimidir, gerçek yükseklik modeli değil.
- **QR yerleşimi** fiziksel tabelaya bağlı; AVM yönetim izni gerekir.

---

## 📄 Lisans ve telif

Bu depo **tek lisans kullanmaz**, üç katmanı ayrı lisanslar:

| Kapsam | Lisans |
|---|---|
| Kaynak kodu (`lib/`, `test/`, `tools/`, `android/`, `ios/`) | **PolyForm Noncommercial 1.0.0** — [LICENSE](LICENSE) |
| Dokümanlar (rapor, sunum, araştırma notları) | **CC BY-NC-SA 4.0** — [NOTICE.md](NOTICE.md) |
| Kat planları, mağaza verisi, marka logoları | Üçüncü kişilerin — [ASSETS.md](ASSETS.md) |

**Kod ile neler yapabilirsin?**

- ✅ İncele, öğren, eğitimde kullan, fork'la, kendi ticari olmayan projende kullan
- ✅ Üniversite / kamu kurumu / STK kullanımı
- ✅ Değiştir — dağıtırsan aynı lisansla dağıt
- ❌ Uygulamayı veya türevini **satamazsın**, ticari ürüne gömüp dağıtamazsın

**Neden MIT değil?** Bu bir ders projesi (YAZ305 Mobil Yazılım Geliştirme) ve
portfolyo çalışması. Kodun okunması ve öğrenilmesi serbest olsun, ama emeğin
ticari ürüne dönüşüp satılması engellensin istendi. PolyForm Noncommercial bu
dengeyi kurar ve App Store dağıtımıyla çelişmez (GPL/AGPL'in aksine).

**Varlıklar hakkında:** Kat planları, mağaza adları ve marka logoları
**ilgili sahiplerine aittir**; bu depoda yalnızca eğitim amaçlı, çevrimdışı bir
demo uygulamasında kullanılmaktadır. Ticari kullanım için Metropol İstanbul AVM
ve marka sahiplerinden izin gerekir. Ayrıntı: [ASSETS.md](ASSETS.md).

---

<sub>Mehmet Efe Aytaş · 241041103 · İstanbul Gedik Üniversitesi — Bilgisayar Mühendisliği
· YAZ305 Mobil Yazılım Geliştirme dersi projesi, Aralık 2026</sub>
