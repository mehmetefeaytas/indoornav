#!/usr/bin/env node
/**
 * INDOORNAV — Veri seti bütünlük doğrulayıcısı
 *
 * Kullanım:
 *   node tools/data_pipeline/validate_dataset.mjs
 *
 * Aşama 1 kabul kriterlerini denetler; PASS/FAIL raporu üretir.
 * Çıkış kodu: tüm kritik kontroller geçerse 0, aksi halde 1.
 */

import { readFile } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const ROOT = join(__dirname, '..', '..');
const DATA = join(ROOT, 'assets', 'data', 'metropol_istanbul');
const MAPS = join(ROOT, 'assets', 'maps', 'metropol_istanbul');

const results = [];
function check(name, critical, pass, detail = '') {
  results.push({ name, critical, pass, detail });
  console.log(`${pass ? '✅' : critical ? '❌' : '⚠️ '} ${name}${detail ? ` — ${detail}` : ''}`);
}

const readJson = async (f) => JSON.parse(await readFile(join(DATA, f), 'utf8'));

async function main() {
  // 0) Dosyalar mevcut mu?
  for (const f of ['building.json', 'floors.json', 'categories.json', 'places.json', 'locations.json', 'node_bindings.json', 'dataset_metadata.json']) {
    check(`dosya: ${f}`, true, existsSync(join(DATA, f)));
  }
  const [building, floors, categories, places, locations, nodes, meta] = await Promise.all(
    ['building.json', 'floors.json', 'categories.json', 'places.json', 'locations.json', 'node_bindings.json', 'dataset_metadata.json'].map(readJson)
  );

  // 1) Katlar
  check('4 kat mevcut', true, floors.length === 4, `bulunan: ${floors.length}`);
  check('kat seviyeleri {-3,-2,-1,0}', true,
    floors.map((f) => f.levelNo).sort((a, b) => a - b).join(',') === '-3,-2,-1,0');
  check("kat ID'leri benzersiz", true, new Set(floors.map((f) => f.floorId)).size === 4);
  for (const f of floors) {
    check(`SVG mevcut ve geçerli: ${f.name}`, true,
      existsSync(join(ROOT, f.mapAsset)) &&
      (await readFile(join(ROOT, f.mapAsset), 'utf8')).includes('<svg'));
  }

  // 2) Kategoriler
  check('37 kategori', true, categories.length === 37, `bulunan: ${categories.length}`);

  // 3) Yerler
  const storePlaces = places.filter((p) => !p.placeType.startsWith('SERVICE') && !['RESTROOM', 'ATM', 'BABY_CARE', 'PRAYER_ROOM', 'INFORMATION', 'VALET'].includes(p.placeType));
  const servicePlaces = places.length - storePlaces.length;
  check('205 mağaza', true, storePlaces.length === 205, `bulunan: ${storePlaces.length}`);
  check('12 hizmet', true, servicePlaces === 12, `bulunan: ${servicePlaces}`);
  check('her yerde placeId benzersiz', true, new Set(places.map((p) => p.placeId)).size === places.length);

  // 4) Resmî site kat dağılımıyla çapraz kontrol
  const floorNoOf = (locId) => {
    if (locId.startsWith('KE3_')) return -3;
    if (locId.startsWith('KE2_')) return -2;
    if (locId.startsWith('KE1_')) return -1;
    if (locId.startsWith('K0_')) return 0;
    return null;
  };
  const perFloorStore = {};
  for (const p of storePlaces)
    for (const fn of new Set(p.floorNos)) perFloorStore[fn] = (perFloorStore[fn] ?? 0) + 1;
  const expected = { '-3': 11, '-2': 83, '-1': 67, '0': 47 };
  for (const [fn, exp] of Object.entries(expected)) {
    check(`kat ${fn} mağaza sayısı = ${exp} (resmî site)`, true, perFloorStore[fn] === exp,
      `bulunan: ${perFloorStore[fn] ?? 0}`);
  }

  // 5) Konumlar — kaynakta 235 ham girdi; KE2_info_01 üç hizmet tarafından
  //    paylaşıldığı için tekilleştirme sonrası 233 benzersiz konum beklenir.
  check('233 benzersiz konum (235 ham girdi, 2 tekrar)', true, locations.length === 233,
    `bulunan: ${locations.length}, ham: ${meta.counts.rawLocationEntries ?? '?'}`);
  check('ham konum girdisi 235 (17+92+74+52)', true, (meta.counts.rawLocationEntries ?? 0) === 235,
    `bulunan: ${meta.counts.rawLocationEntries ?? '?'}`);
  const locIds = new Set(locations.map((l) => l.locationId));
  check("konum ID'leri benzersiz", true, locIds.size === locations.length);
  let prefixMismatch = 0, badNormalize = 0, noGeo = 0, orphan = 0;
  for (const l of locations) {
    if (floorNoOf(l.locationId) !== l.floorNo) prefixMismatch++;
    if (l.normalized && !(l.normalized.x >= 0 && l.normalized.x <= 1 && l.normalized.y >= 0 && l.normalized.y <= 1)) badNormalize++;
    if (!l.bbox) noGeo++;
    if (!l.placeId) orphan++;
  }
  check('konum ID öneki ↔ kat eşleşmesi', true, prefixMismatch === 0, `${prefixMismatch} uyuşmazlık`);
  check('normalize koordinatlar [0,1] aralığında', true, badNormalize === 0, `${badNormalize} sorunlu`);
  check('geometri çıkarımı (kabul: ≥ %90)', false, noGeo <= locations.length * 0.1,
    `geometrisiz: ${noGeo}/${locations.length}`);
  check('her konum bir yere bağlı (kabul: ≥ %95)', false, orphan <= locations.length * 0.05,
    `bağsız: ${orphan}/${locations.length} (SVG'de olup veri tabanında yeri olmayan kiosk vb.)`);

  // 6) Mağaza ↔ konum tutarlılığı
  let brokenRef = 0, storeNoLoc = 0, storeNoNode = 0;
  for (const p of storePlaces) {
    if (!p.locationIds.length) storeNoLoc++;
    if (!p.nodeIds.length) storeNoNode++;
    for (const id of p.locationIds) if (!locIds.has(id)) brokenRef++;
  }
  check('her mağazanın en az 1 konumu var', true, storeNoLoc === 0, `${storeNoLoc} eksik`);
  check('her mağaza düğüm bağlantısına sahip (165 bağ seti)', true, storeNoNode === 0, `${storeNoNode} eksik`);
  check('mağaza → konum referansları geçerli', true, brokenRef === 0, `${brokenRef} kırık`);

  // 7) Düğüm bağları
  check('165 farklı düğüm referansı', true, nodes.length === 165, `bulunan: ${nodes.length}`);
  check('her düğümün en az 1 konumu var', true, nodes.every((n) => n.locationIds.length > 0));
  const nodeLocValid = nodes.every((n) => n.locationIds.every((id) => locIds.has(id)));
  check('düğüm → konum referansları geçerli', true, nodeLocValid);

  // 8) Metadata tutarlılığı
  check('metadata konum sayısı tutarlı', false, meta.counts.locations === locations.length);
  check('bina koordinatı mevcut', true, building.latitude != null && building.longitude != null,
    `${building.latitude}, ${building.longitude}`);
  check('veri kaynağı etiketli', true, building.source && building.verificationStatus === 'verified');

  // Özet
  const critical = results.filter((r) => r.critical);
  const failed = critical.filter((r) => !r.pass);
  console.log('\n──────────────────────────────');
  console.log(`Kontroller: ${results.length} · Kritik: ${critical.length} · Başarısız: ${failed.length}`);
  if (failed.length) {
    console.log('DURUM: ❌ FAIL');
    process.exit(1);
  } else {
    console.log('DURUM: ✅ PASS');
  }
}

main().catch((e) => {
  console.error('[validate] HATA:', e);
  process.exit(1);
});
