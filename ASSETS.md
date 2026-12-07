# Üçüncü Kişi Varlıkları ve Telif Bildirimi

Bu depo **kaynak kodu** ile **veri/varlık** arasında ayrım yapar. Kod PolyForm
Noncommercial 1.0.0 ile lisanslanmıştır; aşağıdaki varlıklar üçüncü kişilere
aittir ve bu lisans kapsamında değildir.

## 1. Kat planları ve mağaza verisi

| Varlık | Kaynak | Hak sahibi |
|---|---|---|
| 4 kat planı SVG (`assets/maps/metropol_istanbul/`) | Metropol İstanbul resmî web sitesi — Mallframe harita servisi (`map-gateway.mallframe.com`, AVM ID `s4SAJYqxl`) | Metropol İstanbul AVM · Mallframe |
| Mağaza/hizmet adları, kategoriler, kat bilgileri | Aynı kaynak + `metropolistanbul.com` mağaza listesi | Metropol İstanbul AVM ve ilgili markalar |
| Bina koordinatı, çalışma saatleri | Resmî site | Metropol İstanbul AVM |

Bu veriler yalnızca **eğitim amaçlı, çevrimdışı bir demo** uygulamasında
kullanılmaktadır. Ticari kullanım, yeniden dağıtım veya başka bir binaya/AVM'ye
uyarlanarak yayınlanması için Metropol İstanbul AVM yönetiminden izin gerekir.

## 2. Marka logoları

`assets/logos/` altındaki 217 logo, harita sağlayıcısının resmî `logoUrl`
alanından **derleme zamanında** indirilmiştir. Logolar ilgili markaların
tescilli markalarıdır; yalnızca uygulama içi tanıtım/atıf amacıyla
kullanılmıştır. Ticari kullanım hakkı verilmez.

## 3. OpenStreetMap verisi

`tools/data_pipeline/raw/osm_bbox.xml` OpenStreetMap katkıcılarından alınmıştır
ve **ODbL 1.0** kapsamındadır. Bu dosya yalnızca araştırma/doğrulama amaçlı
arşivlenmiştir; uygulamanın çalışma zamanı veri setine dahil değildir.

## 4. Yazı tipleri

Dokümanlarda kullanılan Inter ve Poppins, **SIL Open Font License 1.1** ile
lisanslıdır (ders/kişisel kullanım serbest).

## 5. Paket bağımlılıkları

`pubspec.yaml` içindeki Flutter/Dart paketleri kendi lisanslarına tabidir
(çoğunlukla BSD-3-Clause ve MIT). Ayrıntı için `pubspec.lock` ve ilgili
paketlerin depolarına bakınız.

## Özet

```
lib/ test/ tools/ android/ ios/   →  PolyForm Noncommercial 1.0.0
docs/*.docx, docs/*.pdf, docs/*.pptx  →  CC BY-NC-SA 4.0
assets/maps, assets/data, assets/logos →  üçüncü kişilerin, izin gerekir
```

Bu proje bir **ders projesidir** (YAZ305 Mobil Yazılım Geliştirme); ticari bir
ürün değildir ve ticari kullanım için lisanslanmamıştır.
