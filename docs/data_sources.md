# INDOORNAV — Veri Kaynakları Kayıt Defteri
## Metropol İstanbul AVM

| | |
|---|---|
| **Son güncelleme** | 3 Aralık 2026 |
| **Amaç** | Her verinin kaynağını, erişim yöntemini ve doğrulama durumunu kayıt altına almak |
| **Kural** | Kaynağı doğrulanamayan hiçbir veri "gerçek veri" olarak veri setine girmez |

---

## 1. Kaynak Sınıfları

- **PRIMARY** — Resmî kaynak (AVM'nin kendisi veya altyapısı). Veri setinin temeli.
- **SECONDARY** — Bağımsız üçüncü parti; yalnızca çapraz doğrulama için.
- **UNRELIABLE** — Çelişkili/uydurma içerik; **veri setine hiçbir şekilde girmez.**

---

## 2. PRIMARY Kaynaklar

### 2.1 Metropol İstanbul Resmî Web Sitesi

| Alan | Değer |
|---|---|
| **URL** | `https://www.metropolistanbul.com/` |
| **İşleyen** | City Partners (AVM operatörü) |
| **Erişim** | Public HTTP GET |
| **Önemli sayfalar** | `/magazalar`, `/yemek-icme`, `/kat-planlari`, `/hizmetler`, `/sss`, `/iletisim`, `/etkinlikler`, `/cinematica`, `/dasdas` |
| **Sağladığı veri** | Mağaza listesi (isim + kat + logo), kategori listesi (37), hizmet listesi (12, kat bilgili), adres, telefon, e-posta, çalışma saatleri, ulaşım, ATM banka listeleri |
| **Doğrulama** | ✅ DOĞRULANDI — sayfalar 3 Aralık 2026'da indirildi |
| **Not** | Sayfalarda `POST /tr/search/all` arama endpoint'i de var (kullanılmadı) |

**Sabit veriler (bu kaynaktan):**
- Adres: Atatürk Mah. Ataşehir Bulvarı, Ertuğrul Gazi Sk., 34758 Ataşehir/İstanbul
- Telefon: 0850 255 25 52 · E-posta: info@metropolistanbul.com
- Çalışma saatleri: 10:00–22:00
- Ulaşım: M5 (Üsküdar/Samandıra), otobüs 13, 19EK, 10A, 14ŞB, 16M, 19E
- Kat adları: P1, ZEMİN KAT, 1.KAT, 2.KAT

### 2.2 Mallframe Harita Gateway'i (Ana Veri Kaynağı)

| Alan | Değer |
|---|---|
| **URL (iframe)** | `https://map-gateway.mallframe.com/tr/s4SAJYqxl/ny-K4XUKeG/map/{store-slug}` |
| **URL (yönlendirme hedefi)** | `https://map-gateway.mallframe.com/tr/malls/s4SAJYqxl/v2/map?show={store-slug}` |
| **İşleyen** | Mallframe (AVM harita platformu), AVM verisi City Partners CMS |
| **Erişim** | Public HTTP GET (UA başlığı gerekli; 302 redirect takip edilmeli) |
| **Sağladığı veri** | **Gömülü `const data = {...}` JSON (712 KB):** mall bilgileri, koordinat (40.994107, 29.122760), 37 kategori, 205 mağaza (konum + kat + düğüm bağlantısı), 12 hizmet, 4 kat (**tam SVG kat planları**) |
| **Doğrulama** | ✅ DOĞRULANDI — 3 Aralık 2026; ham sayfa `tools/data_pipeline/raw/metropol_map.html` |
| **Veri sürümü** | `updatedAt: 2026-03-31` (mall kaydı); `mall_version: 2` |

**Giriş/çıkış noktaları:** Kat planı SVG'lerinde giriş yönlerini gösteren siyah
şerit oklar (chevron, `<polygon fill="#010101|#171717">`) gömülüdür. Bu oklar
`tools/data_pipeline/extract_entrances.mjs` ile çıkarılıp aynı kattaki en yakın
yürünebilir graf düğümüne bağlanır → `entrances.json` (8 nokta: P1 ×3, Zemin ×3,
1. Kat ×1, 2. Kat ×1). Kaynak bu noktaların **adını** yazmadığı için adlar
"kat + sıra" biçiminde üretilir ve `verificationStatus: "derived"` olarak
işaretlenir; saha ziyaretinde adlar düzeltilebilir.

**Kimlikler:**
- Gateway AVM yayını ID: `s4SAJYqxl`
- City Partners CMS AVM ID: `ny-K4XUKeG`

**Kat kimlikleri:**

| Kat | ID | no |
|---|---|---|
| P1 | `X9R_gBEo_Z` | -3 |
| ZEMİN KAT | `tkRyf01LN-` | -2 |
| 1.KAT | `65nxN57fj0` | -1 |
| 2.KAT | `M-TKF4QU3M` | 0 |

**Konum ID kuralı:** `KE3_*`=P1, `KE2_*`=Zemin, `KE1_*`=1.KAT, `K0_*`=2.KAT.
Alt çizgiden sonra tip gelir: `store_XX`, `atm_XX`, `wc_XX`, `disabledwc_XX`,
`babycare_XX`, `mescit_XX`, `info_XX`, `kiosk_XX`, `vale_XX`.

**İlgili JS varlıkları (dokümantasyon değeri):**
- `https://map-gateway.mallframe.com/assets/js/map-core.js` — veri modeli, i18n, SP çağrısı
- `https://map-gateway.mallframe.com/assets/themes/classic/js/map.js` — tema denetleyicisi
- `https://map-gateway.mallframe.com/assets/components/mechanic-map/dist/map-dist.js` — harita motoru (MechanicMap)

### 2.3 Mallframe En Kısa Yol (SP) API'si

| Alan | Değer |
|---|---|
| **URL** | `POST https://map-gateway-api.mallframe.com/malls/s4SAJYqxl/sp` |
| **Body** | `{"language":"tr","start_location":"<locId>","end_locations":"<locId>","routeType":"auto|accessible|..."}` |
| **Yanıt** | `{nodes: [...], direction: [katNo...], floors: [{no, lines: [{x1,y1,x2,y2,node_level_changer?}]}], end}` |
| **Doğrulama** | ✅ CANLI TEST EDİLDİ (3 sorgu: aynı kat, 4 katlı, accessible) |
| **Kullanım amacı** | Yalnızca **bir kerelik graf rekonstrüksiyonu** (Aşama 2). Uygulama çalışma zamanında ASLA çağırmaz (offline gereksinim). |

**Test kayıtları** (`tools/data_pipeline/routes/` altına kaydedilir):
1. `KE1_store_35` (Adidas) → `K0_store_49A` (1401 Coffee): 30 düğüm, direction [-1,0], escalator geçişi
2. `KE3_store_02` (P1) → `K0_store_32A` (BEYMEN): 17 düğüm, direction [-3,-2,-1,0], 3 escalator
3. `KE2_store_56` → `K0_store_49A` (routeType=accessible): 25 düğüm, direction [-2,-1,0]

**Kullanım politikası:** Rate-limitli (≥1 sn aralık), bir kerelik, toplamda ~100–200
sorgu ile sınırlı örnekleme. Detay: `data_collection_plan.md` §3.

### 2.4 City Partners CMS API (arşiv bilgi)

| Alan | Değer |
|---|---|
| **Bilinen URL** | `https://citypartenrs-cms-api.mallframe.com/json/malls/ny-K4XUKeG/all` |
| **Durum** | ❌ 404 döndürüyor — veri gateway sayfasına gömülü olarak geliyor |
| **Webview endpoint'leri** | `/webview/malls/ny-K4XUKeG/stores/{id}`, `/services/{id}`, `/getting-here`, `/about-us` (kullanılmadı) |

### 2.5 OpenStreetMap

| Alan | Değer |
|---|---|
| **API** | `https://api.openstreetmap.org/api/0.6/map?bbox=29.1190,40.9905,29.1265,40.9975` |
| **Erişim** | Public HTTP GET (UA zorunlu) |
| **Ham veri** | `tools/data_pipeline/raw/osm_bbox.xml` (1.3 MB, 3 Aralık 2026) |
| **İçerik** | 332 way, 234 POI düğümü; **indoor verisi: 0** |
| **AVM kaydı** | `node/6390276660` — "Metropol İstanbul" (`shop=mall`) |
| **Kullanım amacı** | Bina footprint'i (SVG↔metre kalibrasyonu), dış bağlam (yollar/duraklar), geometreferans |
| **Doğrulama** | ✅ İncelendi — indoor verisi olmadığı doğrulandı |
| **Lisans** | ODbL 1.0 (atıf şartlı) |

---

## 3. SECONDARY Kaynaklar (yalnızca çapraz doğrulama)

### 3.1 AVMRehberi.com

| Alan | Değer |
|---|---|
| **URL** | `https://avmrehberi.com/metropol-istanbul-avm` |
| **İçerik** | Kısmi mağaza + kat listesi (örn. Altınyıldız Classics–Zemin, Arby's–1.Kat, Big Chefs–2.Kat) |
| **Doğrulama** | Elde edilen örnekler resmî listeyle uyumlu |
| **Kullanım** | Yalnızca çapraz kontrol; veri setine doğrudan girmez |

### 3.2 TurkiyeAtlas (forum)

| Alan | Değer |
|---|---|
| **URL** | `https://turkiyeatlas.com/forum/en/threads/metropol-istanbul-shops-activities-and-transport.1876/` |
| **İçerik** | Ekim 2026 tarihli ziyaret raporu; hizmet dizisi (danışma/bebek arabası/tekerlekli sandalye Zemin, bebek bakım + engelli WC 2.KAT, ATM P1, vale 1.KAT) |
| **Doğrulama** | Resmî `/hizmetler` verisiyle örtüşüyor |
| **Kullanım** | Destekleyici bilgi |

---

## 4. UNRELIABLE Kaynaklar (KULLANILMAZ)

### 4.1 marmaraysaatdurak.com.tr (ve benzeri "kat planı" siteleri)

| Alan | Değer |
|---|---|
| **URL'ler** | `marmaraysaatdurak.com.tr/metropol-istanbul-kat-plani`, `/metropol-istanbul-kac-katli`, `/metropol-istanbul-starbucks-kat-kac` |
| **İddialar** | "4 katlı (Zemin + 3 kat)"; Zara/H&M/LC Waikiki/Boyner/Media Markt/Teknosa/Mavi/Flo/Mango/Sephora mağaza listeleri |
| **Neden güvenilmez** | Sitesi kendi ifadesiyle "Resmî bir kuruluş değildir. Bilgiler tahminidir." Listede **Zara, H&M, Sephora, Flo, Teknosa Metropol İstanbul'da yok** (resmî 205 mağaza listesinde yoklar); kat yapısı resmî 4 seviyeli (P1+Zemin+1+2) yapıyla çelişiyor |
| **Karar** | ❌ VERİ SETİNE HİÇBİR ŞEKİLDE GİRMEZ |

---

## 5. Kaynak → Veri Eşlemesi (Veri Setinde İzlenebilirlik)

Veri setindeki her kayıt `source` ve `verificationStatus` alanı taşır:

| Veri seti öğesi | source | verificationStatus |
|---|---|---|
| Katlar (4) | `mallframe:gateway:s4SAJYqxl` | `verified` |
| Kat planı SVG'leri | `mallframe:gateway:s4SAJYqxl` | `verified` |
| Mağazalar (205) | `mallframe:gateway:s4SAJYqxl` + `metropolistanbul.com/magazalar` çapraz | `verified` |
| Hizmetler (12) | `metropolistanbul.com/hizmetler` + `mallframe:gateway` | `verified` (5'i konumsuz → `partial`) |
| Kategoriler (37) | `mallframe:gateway:s4SAJYqxl` | `verified` |
| Konum geometrileri (235) | `mallframe:gateway:s4SAJYqxl` (SVG elementleri) | `verified` / `approximate` (eğri poligonlarda bbox yaklaşımı) |
| Düğüm bağları (165) | `mallframe:gateway:s4SAJYqxl` | `verified` (koordinatlar Aşama 2'de türetilecek → `pending`) |
| Rota örnekleri | `mallframe:sp-api:s4SAJYqxl` | `verified` (örneklem) |
| Kalibrasyon | `osm:api:0.6` + saha ölçümü | `estimate` (saha doğrulaması bekleniyor) |

---

## 6. Hukuki ve Etik Notlar

1. **Veri mülkiyeti:** Kat planları ve mağaza verisi, AVM operatörü (City Partners) ve
   harita platformu (Mallframe) mülkiyetindedir. Bu proje **akademik/kişisel amaçlı**
   offline navigasyon çalışmasıdır; veriler yalnızca araştırma amaçlı toplanıp işlenmiştir.
   Ticari kullanım/publishing öncesinde AVM yönetiminden yazılı izin alınmalıdır.
2. **Kamuya açık web sayfaları:** Tüm veriler, resmî sitenin herkese açık sayfalarından
   normal HTTP GET istekleriyle alındı; kimlik doğrulama, oturum açma veya korumalı
   API kırma yoktur. SP API yalnızca tarayıcının da yaptığı standart sorgu formatıyla,
   politeli sınırlar içinde örneklenmiştir.
3. **Çerez politikası:** Site çerez bildirimi yayımlamıştır (Analitik: _ga, _gid, _gat);
   veri toplama sırasında analitik çerez kabul edilmedi.
4. **OSM verisi** ODbL 1.0 lisanslıdır; türev veri setinde OSM'den türeyen kısımlar
   (kalibrasyon değerleri) için atıf korunacaktır.
5. **QR kodlar:** Fiziksel yerleştirme, AVM yönetiminin iznine tabidir (proje brief'i
   gereği). Uygulama yalnızca standart QR içerik formatını okuyacak; konum verisi
   yerel veri tabanından eşleşecek.
6. **KVKK:** Uygulama kullanıcı verisi toplamaz; tüm veri cihaz üzerinde kalır.
