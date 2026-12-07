# INDOORNAV — Aşama 1 Araştırma Raporu
## Metropol İstanbul AVM — Offline Indoor Navigation

| | |
|---|---|
| **Rapor tarihi** | 3 Aralık 2026 |
| **Pilot alan** | Metropol İstanbul AVM, Ataşehir / İstanbul |
| **Aşama** | 1 — Kaynak araştırması |
| **Durum** | ✅ Tamamlandı |
| **Veri indirme yöntemi** | Resmî web sitesi + Mallframe harita gateway'i (public web sayfaları) |

---

## 1. Yönetici Özeti

Metropol İstanbul'un resmî web sitesi incelendiğinde, AVM'nin tüm iç mekân verisinin
**Mallframe** adlı üçüncü taraf interaktif harita platformu üzerinden yayınlandığı tespit
edildi. Bu platformun web gateway sayfası, tarayıcıya gönderdiği 712 KB'lık gömülü JSON
içinde projenin gereksinim duyduğu verilerin neredeyse tamamını içeriyor:

- **4 katın tam SVG kat planı** (P1, Zemin Kat, 1. Kat, 2. Kat — 3500×1500 viewBox)
- **205 mağaza**: isim, kategori, kat, logo, konum ID ve **graf düğümü (node) bağlantısı**
- **12 hizmet noktası**: ATM, WC, engelli WC, bebek bakım odası, mescit, danışma, vale…
- **37 ürün/hizmet kategorisi**
- Her mağaza/hizmet noktasının kat planı üzerindeki **koordinatlı geometrisi** (SVG path)
- Kat geçişlerini (yürüyen merdiven/asansör) işaretleyen, **SVG koordinatlarında gerçek
  rota geometrisi döndüren sunucu tarafı en kısa yol (SP) API'si**

**Sonuç:** Aşama 2'ye (veri seti oluşturma) geçmek için yeterli gerçek veri mevcut.
Tek büyük boşluk, navigasyon grafiğinin tamamının (tüm düğüm koordinatları + kenarlar)
indirilemiyor olması; bu veri SP API'nin kontrollü örneklenmesi ve/veya SVG üzerinden
koridor geometrisinin çıkarılmasıyla yeniden inşa edilebilir (bkz. `data_collection_plan.md`).

---

## 2. Araştırma Yöntemi

1. **Resmî web sitesi sayfa yapısı** incelendi (`https://www.metropolistanbul.com/`).
   Menü yapısı: Mağazalar (`/magazalar`), Restoranlar (`/yemek-icme`), Kat Planları
   (`/kat-planlari`), Hizmetler (`/hizmetler`), SSS (`/sss`), İletişim (`/iletisim`).
2. Mağaza listesi sayfasından **kat filtresi, kategori listesi ve tüm mağaza kartları**
   çıkarıldı; her kartta kat etiketi (P1 / ZEMİN KAT / 1.KAT / 2.KAT) doğrulandı.
3. Örnek mağaza detay sayfası (`/magazalar/adidas`) HTML kaynağı incelendi; gömülü
   **Mallframe harita iframe'i** keşfedildi.
4. İframe'in yönlendirme hedefi (`/tr/malls/s4SAJYqxl/v2/map?show=adidas`) indirildi;
   içeriğindeki `const data = {...}` gömülü JSON ayrıştırıldı.
5. Harita JS dosyaları (`map-core.js`, `classic/js/map.js`) incelenerek veri modeli ve
   **en kısa yol API'sinin sözleşmesi** tespit edildi; API canlı test edildi.
6. **OpenStreetMap** (API bbox sorgusu) kontrolü yapıldı.
7. Üçüncü parti AVM rehberi siteleri güvenilirlik açısından karşılaştırıldı.

Tüm ham çıktılar `tools/data_pipeline/raw/` altında arşivlendi:
`metropol_map.html` (755 KB, gateway sayfası) ve `osm_bbox.xml` (1.3 MB, OSM bbox).

---

## 3. Bulgular

### 3.1 Bina ve Kat Yapısı (DOĞRULANDI — resmî site)

Resmî sitedeki mağaza filtresi **4 kat** gösterir:

| Kat (resmî ad) | Mallframe kat ID | Kat numarası | Konum sayısı | Mağaza sayısı | SVG boyutu |
|---|---|---|---|---|---|
| P1 | `X9R_gBEo_Z` | -3 | 17 | 11 | 35 KB |
| ZEMİN KAT | `tkRyf01LN-` | -2 | 92 | 83 | 73 KB |
| 1.KAT | `65nxN57fj0` | -1 | 74 | 67 | 42 KB |
| 2.KAT | `M-TKF4QU3M` | 0 | 52 | 47 | 30 KB |

- Toplam konum: **235**, toplam mağaza: **205** (4 mağaza birden fazla katta konumlu,
  örn. BOYNER hem Zemin hem 1. Kat).
- Kat numaralandırma mantığı: P1 = -3, Zemin = -2, 1.KAT = -1, 2.KAT = 0.
  (`mall_map_visible_floor_count: 4`)
- SVG kat planları `viewBox="0 0 3500 1500"` — tüm katlar aynı koordinat uzayında,
  katlar arası hizalama mümkün.

> ⚠️ Üçüncü parti sitelerdeki "Metropol İstanbul 4 katlı (Zemin + 3 kat)" bilgisi ve
> Zara/H&M/Sephora gibi mağaza listeleri **yanlıştır**; bu mağazalar resmî listede yok.
> Kaynaklar bölümünde "güvenilmez" olarak işaretlendi.

### 3.2 Konum ID Sistemi (DOĞRULANDI — Mallframe)

```
KE3_xxx  → P1       (-3)
KE2_xxx  → ZEMİN    (-2)
KE1_xxx  → 1.KAT    (-1)
K0_xxx   → 2.KAT    ( 0)
```

Örnekler: `KE1_store_35` (Adidas, 1.KAT), `KE3_atm_01` (ATM, P1), `KE2_wc_02` (WC, Zemin),
`K0_store_49A` (1401 Coffee, 2.KAT).

SVG kat planlarında tespit edilen konum elementleri (ID ile):

| Tip | Kat dağılımı | SVG ID örnekleri |
|---|---|---|
| Mağaza (`store`) | Zemin 147, 1.KAT 71, 2.KAT 55, P1 19 | `KE2_store_56` |
| ATM | P1: 12 nokta | `KE3_atm_01…12` |
| WC | Zemin 3, 1.KAT 3, 2.KAT 2 | `KE2_wc_01` |
| Engelli WC | Zemin 3, 1.KAT 3, 2.KAT 2 | `KE1_disabledwc_01` |
| Bebek bakım odası | Zemin 3, 1.KAT 3, 2.KAT 2 | `K0_babycare_01` |
| Mescit | P1 1 (+ Zemin'de `KE2_mosque` grubu) | `KE3_mescit_01` |
| Danışma | Zemin 1 | `KE2_info_01` |
| Kiosk | Zemin 9, 1.KAT 7, 2.KAT 3 | `KE2_kiosk_01…09` |
| Vale | 1.KAT 1, 2.KAT 2 | `KE1_vale_01` |
| Otopark alanları | P1 6 alan | `park_1_` … `park_5_` |
| Revir | Zemin 1 | `KE2_revir` |

Ayrıca her kat SVG'sinde `rect_KE?_store_XX` biçiminde **264 dikdörtgen element** var
(MechanicMap'in tıklanabilir mağaza alanları).

### 3.3 Mağazalar (DOĞRULANDI — resmî site + Mallframe, çapraz doğrulandı)

- **205 mağaza**, hepsinin konumu ve düğüm bağlantısı var (0 eksik).
- Her mağaza kaydında: `_id`, `slug`, isim, web/e-posta/telefon (varsa), logo URL,
  kategori ID'leri, konum ID'leri, kat bilgisi, **`location_belongs_to_nodes`**
  (mağazanın bağlı olduğu graf düğümü — toplam **165 farklı düğüm** referansı).
- Kat dağılımı: P1 11, Zemin 83, 1.KAT 67, 2.KAT 47.
- Örnek kayıt (Adidas):
  ```json
  {
    "_id": "Tx0k2kc96T", "slug": "adidas", "name": "Adidas",
    "categories": [{"s": "qIyBFJ5c9B"}],
    "locations": [{"s": "KE1_store_35"}],
    "store_locations": [{
      "location_id": "KE1_store_35",
      "location_floorid": "65nxN57fj0",
      "location_belongs_to_nodes": ["dpek6r7MPAVgs"]
    }],
    "floor_numbers": [{"s": "-1"}],
    "floor_names": {"tr": "1.KAT"}
  }
  ```

### 3.4 Kategoriler (DOĞRULANDI)

Resmî sitede 37 kategori; Mallframe verisinde aynı 37 kategori ID ile mevcut:
Aksesuar, Ayakkabı, Beyaz Eşya, Cafe, Döviz, Eczane, Elektronik, Erkek Giyim,
Ev Dekorasyon, Eğlence/Oyuncak, Giyim, Güzellik Merkezi, Hizmet Sektörü, Kadın Giyim,
Kitap/Kırtasiye, Kişisel Bakım/Kuaför, Kozmetik, Kuyumcu/Mücevher, Market, Masaj,
Operatör, Optik Ürünleri, Organik ve Doğal Ürünler, Oyuncak, Parti Malzemeleri,
Pet Shop, Sanat/Eğlence, Spor Giyim/Ayakkabı, Spor Salonu, Takı/Aksesuar, Tekel,
Turizm, Yapı Market/Ev Gereçleri, Yeme/İçme, Züccaciye, Çocuk Giyim, İç Giyim/Giyim.

### 3.5 Hizmet Noktaları (DOĞRULANDI — `/hizmetler` + Mallframe)

12 hizmet, kat bilgileriyle:

| Hizmet | Kat(lar) | Not |
|---|---|---|
| ATM | P1 | C Lobi: DenizBank, Garanti BBVA, VakıfBank — A Lobi: Akbank, Albaraka, QNB, İş Bankası, Yapı Kredi (resmî açıklama metni) |
| Aile WC | — | Harita konumu boş (saha doğrulaması gerekli) |
| Bebek Arabası | Zemin | Danışma üzerinden (`KE2_info_01`) |
| Bebek Bakım Odası | Zemin, 1.KAT, 2.KAT | 7 konum |
| Danışma | Zemin | `KE2_info_01` |
| EasyPoint | — | Harita konumu boş |
| Elektrikli Araç Şarj İstasyonu | — | Harita konumu boş (otopark) |
| Engelli Sandalyesi | Zemin | Danışma üzerinden |
| Engelli WC | Zemin, 1.KAT, 2.KAT | 7 konum |
| Mescit | P1 | `KE3_mescit_01` (Zemin'de `KE2_mosque` grubu da var) |
| Otopark Ödeme Noktası | — | Harita konumu boş |
| Vale | 1.KAT, 2.KAT | 3 konum |

### 3.6 Mallframe Harita Sistemi (ANA VERİ KAYNAĞI)

**Keşif zinciri:**
```
metropolistanbul.com/magazalar/adidas  (resmî site)
  └─ <iframe src="https://map-gateway.mallframe.com/tr/s4SAJYqxl/ny-K4XUKeG/map/adidas">
       └─ 302 → https://map-gateway.mallframe.com/tr/malls/s4SAJYqxl/v2/map?show=adidas
            └─ Sayfa içine gömülü: const data = { mall, categories, buildings, stores, services, levels }
```

**Kimlikler:**
- Gateway/AVM yayını ID: `s4SAJYqxl`
- CMS (City Partners) AVM ID: `ny-K4XUKeG`
- CMS JSON API (404 döner, arşiv amaçlı biliniyor): `citypartenrs-cms-api.mallframe.com/json/malls/ny-K4XUKeG/all`
- Harita API: `https://map-gateway-api.mallframe.com`
- Veri güncelleme tarihi: **31 Mart 2026** (`updatedAt`)

**Kat planı SVG'leri:** Her katın `levels[n].map.svg` alanında tam SVG metni gömülü.
Adobe Illustrator üretimi, `viewBox="0 0 3500 1500"`. İçerik: bina dış hatları
(`floorbackup`), mağaza poligonları (`stores` grubu, koordinatlı `<path>`),
hizmet ikonları (`services` grubu), tıklanabilir dikdörtgenler (`rects` grubu),
otopark alanları (`park` grubu).

**En kısa yol (SP) API'si — canlı test edildi:**
```
POST https://map-gateway-api.mallframe.com/malls/s4SAJYqxl/sp
Content-Type: application/json

{ "language": "tr",
  "start_location": "KE1_store_35",      // Adidas, 1.KAT
  "end_locations":  "K0_store_49A",      // 1401 Coffee, 2.KAT
  "routeType": "auto" }
```

Yanıt (gerçek, kısaltılmış):
```json
{
  "nodes": ["K78","K99","K98","K97","K96","K95","K91","K89","K90","A87","A86",
            "A80","A90","A75","A70","A71","A72","A73","A56","A58","A59","A60",
            "A50","A49","A48","A47","A45","A39","A32","A22"],
  "direction": [-1, 0],
  "floors": [
    { "no": -1, "lines": [
        {"x1":2498,"y1":901,"x2":2607,"y2":885},
        {"x1":2607,"y1":885,"x2":2655,"y2":870},
        ...
        {"x1":2869,"y1":983,"x2":2843,"y2":987,"node_level_changer":"escalator"}
    ]},
    { "no": 0, "lines": [
        {"x1":2796,"y1":853,"x2":2833,"y2":853,"node_level_changer":"escalator"},
        ...
    ]}
  ],
  "end": "K0_store_49A"
}
```

Doğrulanan özellikler:
- Düğüm dizisi (node ID uzayı: `K*`, `A*`, `M*`, `L*` önekleri gözlendi)
- Kat geçiş dizisi (`direction`)
- **Kat planıyla aynı koordinat sisteminde rota çizgi segmentleri** (x1,y1,x2,y2)
- Kat değişim noktaları tip etiketiyle (`node_level_changer: "escalator"`;
  platform i18n sözlüğünde `elevator` ve `stairs` tipleri de tanımlı)
- Çok katlı rota testi: P1 → 2.KAT (`direction: [-3,-2,-1,0]`, 17 düğüm,
  3 yürüyen merdiven geçişi) ✅
- `routeType: "accessible"` parametresi de yanıt döndürüyor (bu örnek rota
  yine de yürüyen merdiven kullandı; erişilebilir rota mantığı Aşama 2'de
  ayrıca incelenecek).

> Not: Resmî sitede yön tarifi modalı kapalı (`mall_sp_api_is_active: false`,
> `mall_iframe_direction_allowed: false`) — site ziyaretçisi yalnızca mağaza konumu
> görüyor. Ancak API endpoint'i doğrudan çağrıldığında çalışıyor. Bu API **yalnızca
> bir kerelik veri toplama** (graf rekonstrüksiyonu) için kullanılacaktır;
> çalışan uygulama tamamen offline olacak ve kendi Dijkstra'sını kullanacak.

### 3.7 AVM Genel Bilgiler (DOĞRULANDI — resmî site)

- **Adres:** Atatürk Mahallesi Ataşehir Bulvarı, Ertuğrul Gazi Sokak, 34758 Ataşehir/İstanbul
- **Telefon:** 0850 255 25 52 — **E-posta:** info@metropolistanbul.com
- **Koordinat (Mallframe kaydı):** 40.994107, 29.122760
- **Çalışma saatleri:** 10:00 – 22:00
- **Ulaşım:** M5 Metro (Üsküdar–Samandıra), otobüs 13, 19EK, 10A, 14ŞB, 16M, 19E
- **Evcil hayvan politikası:** yasaklı ırklar alınmıyor, tasmalı gezdirme zorunlu
- **Mobil uygulama:** App Store ve Google Play'de mevcut (sitede indirme linkleri)

### 3.8 OpenStreetMap (İNCLENDİ — indoor verisi yok)

Bina çevresi (~300 m yarıçap) OSM API bbox sorgusuyla indirildi:

- **Indoor etiketli öğe: 0** — Metropol İstanbul için OSM'de indoor haritalama yok.
- AVM, OSM'de POI düğümü olarak kayıtlı: `node/6390276660` (`shop=mall`).
- Karma kullanımlı proje çevresi haritalı: A Blok (70 kat), B/C Blok (28 kat) rezidanslar,
  D1–D11 ticari bloklar, Cami, Migros vb.
- **Kullanım amacı:** bina footprint'i (coğrafi kalibrasyon), dış bağlam (yollar, duraklar),
  geometreferans. Indoor navigasyon verisi olarak **kullanılamaz**.

### 3.9 Üçüncü Parti Kaynaklar (GÜVENİLİRLİK ANALİZİ)

| Kaynak | Durum | Not |
|---|---|---|
| metropolistanbul.com (resmî) | ✅ BİRİNCİL | Tüm verilerin doğrulama referansı |
| Mallframe gateway (resmî sitenin altyapısı) | ✅ BİRİNCİL | Kat planları, konumlar, düğüm bağları |
| map-gateway-api.mallframe.com `/sp` | ✅ BİRİNCİL (test edildi) | Graf rekonstrüksiyonu için örneklem kaynağı |
| avmrehberi.com | ⚠️ İKİNCİL | Kısmi mağaza+kat listesi; çapraz kontrol için |
| TurkiyeAtlas (forum) | ⚠️ ÜÇÜNCÜL | Resmî hizmet dizisiyle örtüşüyor; yalnızca destek |
| marmaraysaatdurak.com.tr | ❌ GÜVENİLMEZ | Var olmayan mağazalar (Zara, H&M, Sephora), yanlış kat sayısı — **kullanılmayacak** |

---

## 4. Veri Modeli Eşlemesi (Mallframe → INDOORNAV)

| Mallframe alanı | INDOORNAV hedefi | Not |
|---|---|---|
| `levels[n]` | `floors` tablosu | id, kat no, isim, SVG varlık dosyası |
| `levels[n].map.svg` | `assets/maps/metropol_istanbul/floor_XX.svg` | 3500×1500 → normalize 0–1 |
| `stores[n]` | `places` + `nodes` (STORE tipi) | kategori → yer tipi eşlemesi |
| `services[n]` | `places` + `nodes` (RESTROOM/SERVICE_POINT vb.) | |
| `stores[n].store_locations[].location_belongs_to_nodes` | `edges` girdisi (mağaza↔koridor) | 165 düğüm referansı |
| SVG `path/rect` elementleri | düğüm koordinatları (bbox merkez) | normalize x,y |
| SP API `floors[].lines` | koridor kenar geometrisi + `node_level_changer` → ELEVATOR/ESCALATOR/STAIRS | Aşama 2 rekonstrüksiyon |
| `categories` | `categories` tablosu | 37 kayıt |

---

## 5. Eksik Veriler ve Riskler

| # | Eksik/Risk | Açıklama | Çözüm yolu |
|---|---|---|---|
| 1 | Tam koridor grafı (tüm düğüm koordinatları + kenarlar) | Mallframe grafı sunucu tarafında; toplu indirme endpoint'i yok (404) | SP API örneklemesi + SVG koridor çıkarımı (Aşama 2 planı) |
| 2 | Asansör/merdiven konumları | SVG'de açık ID'li değil; SP yanıtlarında `node_level_changer` olarak görünüyor | Rota örneklemesi + SVG görsel inceleme + saha |
| 3 | Giriş/çıkış kapıları | SVG'de etiketlenmemiş | SVG inceleme + saha çalışması |
| 4 | Metre kalibrasyonu | SVG birim ↔ metre dönüşü bilinmiyor | OSM bina footprint'i + saha ölçümü (kalibrasyon noktaları) |
| 5 | Boş konumlu hizmetler | Aile WC, EasyPoint, EV şarj, Otopark Ödeme noktalarının harita konumu yok | AVM yönetiminden bilgi / saha |
| 6 | Hukuki durum | Veri City Partners / Mallframe mülkiyetinde | Akademik/kişisel kullanım kapsamının netleştirilmesi; ticari kullanım için izin (bkz. plan) |
| 7 | QR fiziksel yerleşim | AVM yönetim izni gerekli | Brief'te zaten tanımlı; Aşama 6'da şema üretilecek |

---

## 6. Sonuç ve Öneri

1. **Aşama 1 başarılı:** Gerçek, doğrulanabilir ve makine tarafından işlenebilir veri
   bulundu. Hiçbir sahte veri üretilmesi gerekmiyor.
2. **Aşama 2'ye geçilebilir:** `tools/data_pipeline/` altındaki scriptler gateway
   sayfasından normalize veri seti üretir (4 SVG + 205 mağaza + 12 hizmet + 235 konum
   + 165 düğüm bağlantısı + 37 kategori).
3. **Graf rekonstrüksiyonu** SP API örneklemesiyle yapılmalı; politeli (rate-limitli,
   bir kerelik) toplama stratejisi `data_collection_plan.md` içinde tanımlı.
4. Aşama 3–6 (Dijkstra, SQLite, harita, uygulama) bu veri seti üzerine kurulacak;
   mimari önerisi `data_collection_plan.md` §6'da.

---

*Bu rapor `docs/data_sources.md` (kaynak kayıt defteri) ve `docs/data_collection_plan.md`
(Aşama 2+ veri toplama planı) ile birlikte okunmalıdır.*
