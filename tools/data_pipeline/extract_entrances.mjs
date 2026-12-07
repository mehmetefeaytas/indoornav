#!/usr/bin/env node
/**
 * Giriş/çıkış noktalarını resmî kat planlarından çıkarır.
 *
 * Kaynak: Mallframe kat planı SVG'leri. Planlarda giriş yönlerini gösteren
 * siyah şerit okları (chevron) `<polygon>` olarak çizilmiştir; bunların
 * merkezleri giriş/çıkış noktası kabul edilir. Her ok, aynı kattaki en yakın
 * yürünebilir graf düğümüne (CORRIDOR/JUNCTION) bağlanır — böylece rota
 * motoru doğrudan kullanabilir.
 *
 * Dürüstlük notu: kaynakta girişlerin ADI etiketlenmemiştir. Bu yüzden ad,
 * kat adı + sıra numarasından üretilir ve `verificationStatus: "derived"`
 * olarak işaretlenir. Saha ziyaretinde adlar düzeltilebilir.
 *
 * Çalıştırma: node tools/data_pipeline/extract_entrances.mjs
 * Girdi : assets/maps/metropol_istanbul/floor_*.svg + assets/data/.../graph_nodes.json
 * Çıktı : assets/data/metropol_istanbul/entrances.json
 */
import { readFile, writeFile } from 'node:fs/promises';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const MAPS = join(ROOT, 'assets', 'maps', 'metropol_istanbul');
const DATA = join(ROOT, 'assets', 'data', 'metropol_istanbul');

const FLOORS = [
  { floorNo: -3, file: 'floor_p1.svg', label: 'P1' },
  { floorNo: -2, file: 'floor_zemin.svg', label: 'Zemin Kat' },
  { floorNo: -1, file: 'floor_1kat.svg', label: '1. Kat' },
  { floorNo: 0, file: 'floor_2kat.svg', label: '2. Kat' },
];

/** Ok olarak kabul edilen dolgu renkleri (planda siyah şerit oklar). */
const CHEVRON_FILLS = new Set(['#010101', '#171717', '#161616']);
/** Ok boyutu aralığı (SVG birimi) — küçük ikonlar (WC, mescit) elenir. */
const MIN_SIDE = 20;
const MAX_SIDE = 70;
const MIN_POINTS = 5;
const MAX_POINTS = 7;

function parsePolygon(tag) {
  const points = /points="([^"]+)"/.exec(tag)?.[1];
  if (!points) return null;
  const nums = points.trim().split(/[\s,]+/).map(Number).filter((n) => Number.isFinite(n));
  if (nums.length < 6 || nums.length % 2 !== 0) return null;
  const pts = [];
  for (let i = 0; i < nums.length; i += 2) pts.push([nums[i], nums[i + 1]]);
  return pts;
}

function bbox(pts) {
  const xs = pts.map((p) => p[0]);
  const ys = pts.map((p) => p[1]);
  return { x0: Math.min(...xs), y0: Math.min(...ys), x1: Math.max(...xs), y1: Math.max(...ys) };
}

/** SVG'den giriş oklarını (merkez + boyut) çıkarır. */
export function findChevrons(svg) {
  const out = [];
  const re = /<polygon\b[^>]*>/g;
  let m;
  while ((m = re.exec(svg)) !== null) {
    const tag = m[0];
    const fill = (/fill="([^"]+)"/.exec(tag)?.[1] || '').toLowerCase();
    if (!CHEVRON_FILLS.has(fill)) continue;
    const pts = parsePolygon(tag);
    if (!pts || pts.length < MIN_POINTS || pts.length > MAX_POINTS) continue;
    const b = bbox(pts);
    const w = b.x1 - b.x0;
    const h = b.y1 - b.y0;
    if (w < MIN_SIDE || h < MIN_SIDE || w > MAX_SIDE || h > MAX_SIDE) continue;
    const cx = Number(((b.x0 + b.x1) / 2).toFixed(1));
    const cy = Number(((b.y0 + b.y1) / 2).toFixed(1));
    // Planda aynı ok iki kez (farklı katmanlar) çizilmiş; merkeze göre tekilleştir.
    if (out.some((c) => Math.abs(c.x - cx) < 6 && Math.abs(c.y - cy) < 6)) continue;
    out.push({ x: cx, y: cy, width: Number(w.toFixed(1)), height: Number(h.toFixed(1)) });
  }
  // Okunabilir, deterministik sıra: soldan sağa, yukarıdan aşağıya.
  out.sort((a, b) => (a.x - b.x) || (a.y - b.y));
  return out;
}

const WALKABLE = new Set(['CORRIDOR', 'JUNCTION']);

/** Aynı kattaki en yakın yürünebilir düğüm (Öklid, SVG birimi). */
export function nearestNode(nodes, floorNo, x, y) {
  let best = null;
  for (const n of nodes) {
    if (n.floorNo !== floorNo || !WALKABLE.has(n.nodeType)) continue;
    const d = Math.hypot(n.x - x, n.y - y);
    if (best === null || d < best.distance) best = { node: n, distance: d };
  }
  return best;
}

async function main() {
  const rawNodes = JSON.parse(await readFile(join(DATA, 'graph_nodes.json'), 'utf8'));
  const nodes = rawNodes.map((n) => ({
    nodeId: n.nodeId,
    floorNo: n.floorNo,
    nodeType: n.nodeType,
    x: n.x,
    y: n.y,
  }));

  const entrances = [];
  const perFloor = {};
  for (const floor of FLOORS) {
    const svg = await readFile(join(MAPS, floor.file), 'utf8');
    const chevrons = findChevrons(svg);
    perFloor[floor.label] = chevrons.length;
    chevrons.forEach((c, i) => {
      const near = nearestNode(nodes, floor.floorNo, c.x, c.y);
      if (!near) return;
      entrances.push({
        entranceId: `ent_${floor.floorNo < 0 ? 'm' + -floor.floorNo : floor.floorNo}_${i + 1}`,
        buildingId: 'metropol_istanbul',
        floorNo: floor.floorNo,
        floorLabel: floor.label,
        name: `${floor.label} Giriş/Çıkış ${i + 1}`,
        shortName: `Giriş/Çıkış ${i + 1}`,
        x: c.x,
        y: c.y,
        nodeId: near.node.nodeId,
        nodeDistanceUnits: Number(near.distance.toFixed(1)),
        verificationStatus: 'derived',
        source: `mallframe:svg:${floor.file}:chevron:${i + 1}`,
        note: 'Resmî kat planındaki giriş oku; ad kaynakta etiketli değil.',
      });
    });
  }

  const payload = {
    generatedAt: new Date().toISOString(),
    generator: 'tools/data_pipeline/extract_entrances.mjs',
    source: 'assets/maps/metropol_istanbul/*.svg (Mallframe resmî kat planı, giriş okları)',
    counts: { total: entrances.length, perFloor },
    method:
      'Siyah giriş oklarının (chevron) merkezi; aynı kattaki en yakın yürünebilir ' +
      'graf düğümüne bağlanır. Adlar kaynakta olmadığı için kat + sıra ile üretildi.',
    entrances,
  };

  await writeFile(join(DATA, 'entrances.json'), JSON.stringify(payload, null, 2) + '\n', 'utf8');
  console.log(`[entrances] ${entrances.length} giriş/çıkış yazıldı → entrances.json`);
  for (const [label, count] of Object.entries(perFloor)) {
    console.log(`  ${label}: ${count}`);
  }
  const far = entrances.filter((e) => e.nodeDistanceUnits > 60);
  if (far.length) {
    console.log(`  ⚠ ${far.length} giriş düğümden uzak (>60 birim):`);
    for (const f of far) console.log(`    ${f.entranceId} → ${f.nodeId} (${f.nodeDistanceUnits})`);
  }
}

const invokedDirectly = process.argv[1] && process.argv[1].endsWith('extract_entrances.mjs');
if (invokedDirectly) {
  main().catch((e) => {
    console.error('[entrances] HATA:', e);
    process.exit(1);
  });
}
