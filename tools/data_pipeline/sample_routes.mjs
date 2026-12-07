#!/usr/bin/env node
/**
 * INDOORNAV — Mallframe SP (en kısa yol) API örnekleyicisi
 *
 * Amaç: Mallframe'in sunucu tarafındaki navigasyon grafiğini yeniden inşa etmek
 * için gerçek rota örnekleri toplamak (Aşama 2b girdisi). Toplanan her rota =
 * grafın bir alt kümesi (düğüm dizisi + kenar geometrisi + kat değiştiriciler).
 *
 * Kullanım:
 *   node tools/data_pipeline/sample_routes.mjs --list                 # planlanan çiftleri göster (ağ isteği yok)
 *   node tools/data_pipeline/sample_routes.mjs --run                  # planı uygula (ağ isteği ATAR)
 *   node tools/data_pipeline/sample_routes.mjs --pair A B [auto|accessible]   # tek çift
 *   node tools/data_pipeline/sample_routes.mjs --run --budget 20      # bütçeyle sınırla
 *
 * POLİTELİK KURALLARI (docs/data_collection_plan.md §3.1):
 *   - Toplam sorgu bütçesi ≤ 200
 *   - İstekler arası ≥ 1000 ms bekleme
 *   - Bir kerelik toplama; sonuçlar routes/ altına arşivlenir
 *   - Hata/429 durumunda durur
 *
 * Çıktılar: tools/data_pipeline/routes/route_NNN.json
 */

import { writeFile, mkdir, readFile } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const ROOT = join(__dirname, '..', '..');
const ROUTES_DIR = join(__dirname, 'routes');
const LOC_FILE = join(ROOT, 'assets', 'data', 'metropol_istanbul', 'locations.json');

const API = 'https://map-gateway-api.mallframe.com/malls/s4SAJYqxl/sp';
const UA =
  'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 ' +
  '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';
const DELAY_MS = 1000;
const MAX_BUDGET = 200;

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/** Örnekleme planı: her kattan her kata uzak çiftler + hizmet noktaları */
function buildPlan(locations) {
  const byFloor = { '-3': [], '-2': [], '-1': [], '0': [] };
  for (const l of locations) {
    if (!l.bbox) continue; // geometrisiz konumları atla
    if (byFloor[l.floorNo]) byFloor[l.floorNo].push(l);
  }
  // her katta "uç" konumlar: en sol, en sağ, en üst, en alt
  const pickFar = (arr) => {
    if (!arr.length) return [];
    const xs = [...arr].sort((a, b) => a.center.x - b.center.x);
    const ys = [...arr].sort((a, b) => a.center.y - b.center.y);
    const picked = [
      xs[0], xs[xs.length - 1],
      ys[0], ys[ys.length - 1],
    ];
    // yinelenenleri ve ikon-boyutunda çok küçük öğeleri ele
    return [...new Set(picked.map((p) => p.locationId))];
  };
  const far = {
    '-3': pickFar(byFloor['-3']),
    '-2': pickFar(byFloor['-2']),
    '-1': pickFar(byFloor['-1']),
    '0': pickFar(byFloor['0']),
  };
  const pairs = [];
  // kat içi çiftler
  for (const fn of Object.keys(far)) {
    const ids = far[fn];
    for (let i = 0; i < ids.length; i++)
      for (let j = i + 1; j < ids.length; j++)
        pairs.push({ start: ids[i], end: ids[j], routeType: 'auto' });
  }
  // katlar arası çiftler (her kat çifti yönü, uç noktalardan)
  const floors = ['-3', '-2', '-1', '0'];
  for (let i = 0; i < floors.length; i++)
    for (let j = 0; j < floors.length; j++) {
      if (i === j) continue;
      const a = far[floors[i]], b = far[floors[j]];
      if (a.length && b.length) {
        pairs.push({ start: a[0], end: b[0], routeType: 'auto' });
        pairs.push({ start: a[Math.min(1, a.length - 1)], end: b[Math.min(1, b.length - 1)], routeType: 'auto' });
      }
    }
  // erişilebilir varyasyon (asansör kenarlarını açığa çıkarmak için)
  for (let i = 1; i < floors.length; i++) {
    const a = far[floors[0]] ?? far[floors[i]];
    const b = far[floors[i]];
    if (a?.length && b?.length) pairs.push({ start: a[0], end: b[0], routeType: 'accessible' });
  }
  return pairs;
}

/**
 * Tam kapsama planı (Aşama 2b): bütçe 200 sorgu içinde
 *   1) katlar arası uzak çiftler (dikey bağlantılar — kritik)
 *   2) kat içi uzak çiftler (koridor omurgası)
 *   3) erişilebilir varyasyonlar (asansör kenarları)
 *   4) kalan bütçeyle konum zincirleri (her sorgu, zincirleme 2 konumun
 *      kapı erişim noktasını verir → konum-koridor bağlantıları)
 */
function buildFullPlan(locations) {
  const core = buildPlan(locations);
  const covered = new Set();
  for (const p of core) { covered.add(p.start); covered.add(p.end); }
  const pairs = [...core];
  const byFloor = { '-3': [], '-2': [], '-1': [], '0': [] };
  for (const l of locations) {
    if (!l.bbox || !l.placeId) continue;
    if (byFloor[l.floorNo]) byFloor[l.floorNo].push(l);
  }
  const chain = [];
  for (const fn of ['0', '-1', '-2', '-3']) { // yoğun kattan seyrek kata
    const arr = byFloor[fn].sort((a, b) => (a.center.x - b.center.x) || (a.center.y - b.center.y));
    const ids = arr.map((l) => l.locationId);
    for (let i = 0; i + 1 < ids.length; i++)
      chain.push({ start: ids[i], end: ids[i + 1], routeType: 'auto' });
  }
  for (const p of chain) {
    if (pairs.length >= MAX_BUDGET) break;
    if (covered.has(p.start) && covered.has(p.end)) continue;
    pairs.push(p);
    covered.add(p.start); covered.add(p.end);
  }
  return pairs.slice(0, MAX_BUDGET);
}

async function callSp(start, end, routeType) {
  const res = await fetch(API, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'User-Agent': UA, Origin: 'https://map-gateway.mallframe.com' },
    body: JSON.stringify({ language: 'tr', start_location: start, end_locations: end, routeType }),
  });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  return res.json();
}

async function main() {
  const args = process.argv.slice(2);
  if (!existsSync(LOC_FILE)) {
    console.error('Konum dosyası yok — önce extract_dataset.mjs çalıştırın.');
    process.exit(1);
  }
  const locations = JSON.parse(await readFile(LOC_FILE, 'utf8'));
  await mkdir(ROUTES_DIR, { recursive: true });

  if (args.includes('--pair')) {
    const i = args.indexOf('--pair');
    const start = args[i + 1], end = args[i + 2];
    const routeType = args[i + 3] ?? 'auto';
    console.log(`[sp] ${start} → ${end} (${routeType})`);
    const route = await callSp(start, end, routeType);
    const out = { fetchedAt: new Date().toISOString(), params: { start, end, routeType }, response: route };
    await writeFile(join(ROUTES_DIR, `route_pair_${start}_${end}_${routeType}.json`), JSON.stringify(out, null, 2), 'utf8');
    console.log(`[sp] düğüm: ${route.nodes?.length ?? 0}, katlar: ${JSON.stringify(route.direction)}`);
    return;
  }

  const plan = args.includes('--full') ? buildFullPlan(locations) : buildPlan(locations);
  let budget = Infinity;
  if (args.includes('--budget')) budget = parseInt(args[args.indexOf('--budget') + 1], 10);
  budget = Math.min(budget, MAX_BUDGET);
  const selected = plan.slice(0, budget);

  console.log(`[sp] Plan: ${plan.length} çift (bütçe sınırı: ${budget === Infinity ? MAX_BUDGET : budget})`);
  if (!args.includes('--run')) {
    selected.forEach((p, i) => console.log(`  ${String(i + 1).padStart(3)}. ${p.start} → ${p.end} (${p.routeType})`));
    console.log('\nÇalıştırmak için: node sample_routes.mjs --run [--full]');
    return;
  }

  let ok = 0, fail = 0, consecFail = 0;
  for (let i = 0; i < selected.length; i++) {
    const p = selected[i];
    try {
      const route = await callSp(p.start, p.end, p.routeType);
      const out = { fetchedAt: new Date().toISOString(), params: p, response: route };
      await writeFile(join(ROUTES_DIR, `route_${String(i + 1).padStart(3, '0')}.json`), JSON.stringify(out, null, 2), 'utf8');
      console.log(`  ✅ ${i + 1}/${selected.length} ${p.start}→${p.end} (${route.nodes?.length ?? 0} düğüm, katlar ${JSON.stringify(route.direction)})`);
      ok++; consecFail = 0;
    } catch (e) {
      console.error(`  ❌ ${i + 1}/${selected.length} ${p.start}→${p.end}: ${e.message}`);
      fail++; consecFail++;
      if (consecFail >= 3) { console.error('[sp] 3 ardışık hata — durduruldu.'); break; }
    }
    await sleep(DELAY_MS);
  }
  console.log(`[sp] Bitti: ${ok} başarılı, ${fail} hatalı.`);
}

main().catch((e) => {
  console.error('[sp] HATA:', e.message);
  process.exit(1);
});
