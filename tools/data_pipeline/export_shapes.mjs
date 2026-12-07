#!/usr/bin/env node
/**
 * export_shapes.mjs
 *
 * Mevcut doğrulanmış kat planı SVG'lerinden mağaza/hizmet poligonlarını
 * (dolgu alanlarını) çıkarır → assets/data/metropol_istanbul/location_shapes.json
 *
 * Neden ayrı betik?
 *  - locations.json yalnızca bbox + merkez taşıyor; taban dolgusu için gerçek
 *    poligon gerekiyor. Veri setinin doğrulanmış alanlarını (locations.json)
 *    değiştirmeden yeni, türetilmiş bir asset üretmek geri izlenebilirliği korur.
 *  - Girdi: assets/maps/**\/*.svg (resmi Mallframe haritasının birebir kopyası)
 *  - Çıktıdaki her şekil kaynak SVG'deki path `id`'si ile eşleşir.
 *
 * Kullanım:  node tools/data_pipeline/export_shapes.mjs
 */

import { readFile, writeFile, readdir } from 'node:fs/promises';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const ROOT = join(HERE, '..', '..');
const MAPS_DIR = join(ROOT, 'assets', 'maps', 'metropol_istanbul');
const DATA_DIR = join(ROOT, 'assets', 'data', 'metropol_istanbul');

const FLOOR_BY_FILE = {
  'floor_p1.svg': -3,
  'floor_zemin.svg': -2,
  'floor_1kat.svg': -1,
  'floor_2kat.svg': 0,
};

// ------------------------------------------------------------------ ayrıştırma

const attr = (attrs, name) => {
  const m = attrs.match(new RegExp(`\\b${name}\\s*=\\s*"([^"]*)"`, 'i'));
  return m ? m[1] : null;
};

const nums = (s) => (s.match(/-?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?/g) ?? []).map(Number);

/** SVG path `d` → düzleştirilmiş nokta listesi (eğriler örneklenir). */
function flattenPath(d, curveSteps = 8) {
  const tokens = d.match(/[MmLlHhVvCcSsQqTtAaZz]|-?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?/g) ?? [];
  const pts = [];
  if (!tokens.length) return pts;

  let cx = 0, cy = 0, sx = 0, sy = 0;
  let px = 0, py = 0, hasCtrl = false;
  let cmd = null;
  let i = 0;
  const num = () => Number(tokens[i++]);
  const push = (x, y) => {
    if (!Number.isFinite(x) || !Number.isFinite(y)) return;
    const last = pts[pts.length - 1];
    if (!last || Math.abs(last[0] - x) > 1e-6 || Math.abs(last[1] - y) > 1e-6) pts.push([x, y]);
  };

  const curve = (x1, y1, x2, y2, x3, y3) => {
    for (let t = 1; t <= curveSteps; t++) {
      const u = t / curveSteps, v = 1 - u;
      const bx = v * v * v * cx + 3 * v * v * u * x1 + 3 * v * u * u * x2 + u * u * u * x3;
      const by = v * v * v * cy + 3 * v * v * u * y1 + 3 * v * u * u * y2 + u * u * u * y3;
      push(bx, by);
    }
    cx = x3; cy = y3;
  };
  const quad = (x1, y1, x2, y2) => {
    for (let t = 1; t <= curveSteps; t++) {
      const u = t / curveSteps, v = 1 - u;
      push(v * v * cx + 2 * v * u * x1 + u * u * x2, v * v * cy + 2 * v * u * y1 + u * u * y2);
    }
    cx = x2; cy = y2;
  };

  while (i < tokens.length) {
    const t = tokens[i];
    if (/^[A-Za-z]$/.test(t)) {
      cmd = t;
      i++;
      if (t === 'Z' || t === 'z') {
        cx = sx; cy = sy;
        hasCtrl = false;
      }
      continue;
    }
    if (!cmd) { i++; continue; }

    switch (cmd) {
      case 'M':
        cx = num(); cy = num(); sx = cx; sy = cy;
        push(cx, cy); cmd = 'L'; hasCtrl = false; break;
      case 'm':
        cx += num(); cy += num(); sx = cx; sy = cy;
        push(cx, cy); cmd = 'l'; hasCtrl = false; break;
      case 'L': cx = num(); cy = num(); push(cx, cy); hasCtrl = false; break;
      case 'l': cx += num(); cy += num(); push(cx, cy); hasCtrl = false; break;
      case 'H': cx = num(); push(cx, cy); hasCtrl = false; break;
      case 'h': cx += num(); push(cx, cy); hasCtrl = false; break;
      case 'V': cy = num(); push(cx, cy); hasCtrl = false; break;
      case 'v': cy += num(); push(cx, cy); hasCtrl = false; break;
      case 'C': {
        const x1 = num(), y1 = num(), x2 = num(), y2 = num(), x3 = num(), y3 = num();
        curve(x1, y1, x2, y2, x3, y3); px = x2; py = y2; hasCtrl = true; break;
      }
      case 'c': {
        const x1 = cx + num(), y1 = cy + num(), x2 = cx + num(), y2 = cy + num(), x3 = cx + num(), y3 = cy + num();
        curve(x1, y1, x2, y2, x3, y3); px = x2; py = y2; hasCtrl = true; break;
      }
      case 'S': {
        const ox = cx, oy = cy;
        const x2 = num(), y2 = num(), x3 = num(), y3 = num();
        const x1 = hasCtrl ? 2 * ox - px : ox, y1 = hasCtrl ? 2 * oy - py : oy;
        curve(x1, y1, x2, y2, x3, y3); px = x2; py = y2; hasCtrl = true; break;
      }
      case 's': {
        const ox = cx, oy = cy;
        const x2 = cx + num(), y2 = cy + num(), x3 = cx + num(), y3 = cy + num();
        const x1 = hasCtrl ? 2 * ox - px : ox, y1 = hasCtrl ? 2 * oy - py : oy;
        curve(x1, y1, x2, y2, x3, y3); px = x2; py = y2; hasCtrl = true; break;
      }
      case 'Q': {
        const x1 = num(), y1 = num(), x2 = num(), y2 = num();
        quad(x1, y1, x2, y2); px = x1; py = y1; hasCtrl = true; break;
      }
      case 'q': {
        const x1 = cx + num(), y1 = cy + num(), x2 = cx + num(), y2 = cy + num();
        quad(x1, y1, x2, y2); px = x1; py = y1; hasCtrl = true; break;
      }
      case 'T':
      case 't': {
        const ox = cx, oy = cy;
        const rel = cmd === 't';
        const x2 = rel ? cx + num() : num();
        const y2 = rel ? cy + num() : num();
        const x1 = hasCtrl ? 2 * ox - px : ox, y1 = hasCtrl ? 2 * oy - py : oy;
        quad(x1, y1, x2, y2); hasCtrl = false; break;
      }
      case 'A':
      case 'a': {
        const rel = cmd === 'a';
        num(); num(); num(); num(); num(); // rx ry rot large-arc sweep
        const x = rel ? cx + num() : num();
        const y = rel ? cy + num() : num();
        cx = x; cy = y; push(cx, cy); hasCtrl = false; break;
      }
      default:
        i++; break;
    }
  }
  return pts;
}

/** SVG içindeki id'li şekiller → Map<id, [[x,y],...]> */
function scanShapes(svg) {
  const out = new Map();
  const re = /<(path|rect|polygon|polyline)\b([^>]*?)\/?>/gi;
  let m;
  while ((m = re.exec(svg))) {
    const tag = m[1].toLowerCase();
    const attrs = m[2];
    const id = attr(attrs, 'id');
    if (!id) continue;
    let pts = [];
    if (tag === 'path') {
      pts = flattenPath(attr(attrs, 'd') ?? '');
    } else if (tag === 'polygon' || tag === 'polyline') {
      const n = nums(attr(attrs, 'points') ?? '');
      for (let i = 0; i + 1 < n.length; i += 2) pts.push([n[i], n[i + 1]]);
    } else {
      const x = Number(attr(attrs, 'x') ?? 0);
      const y = Number(attr(attrs, 'y') ?? 0);
      const w = Number(attr(attrs, 'width') ?? 0);
      const h = Number(attr(attrs, 'height') ?? 0);
      if (w > 0 && h > 0) pts = [[x, y], [x + w, y], [x + w, y + h], [x, y + h]];
    }
    if (pts.length >= 3) out.set(id, pts);
  }
  return out;
}

/** Noktaları 0.01 birim duyarlılığa yuvarlar (dosya boyutu). */
const round = (pts) => pts.map(([x, y]) => [Math.round(x * 100) / 100, Math.round(y * 100) / 100]);

// ------------------------------------------------------------------ ana akış

async function main() {
  const locations = JSON.parse(await readFile(join(DATA_DIR, 'locations.json'), 'utf8'));
  const byFloor = new Map();
  for (const l of locations) {
    if (!byFloor.has(l.floorNo)) byFloor.set(l.floorNo, []);
    byFloor.get(l.floorNo).push(l);
  }

  const files = (await readdir(MAPS_DIR)).filter((f) => f.endsWith('.svg'));
  const shapes = [];
  let matched = 0, missing = [];

  for (const file of files) {
    const floorNo = FLOOR_BY_FILE[file];
    if (floorNo === undefined) continue;
    const svg = await readFile(join(MAPS_DIR, file), 'utf8');
    const map = scanShapes(svg);
    for (const loc of byFloor.get(floorNo) ?? []) {
      const pts = map.get(loc.locationId);
      if (!pts) { missing.push(loc.locationId); continue; }
      matched++;
      shapes.push({
        locationId: loc.locationId,
        floorNo,
        placeId: loc.placeId,
        placeType: loc.placeType,
        points: round(pts),
      });
    }
  }

  shapes.sort((a, b) => a.locationId.localeCompare(b.locationId));
  const outPath = join(DATA_DIR, 'location_shapes.json');
  const payload = {
    generatedAt: new Date().toISOString(),
    generator: 'tools/data_pipeline/export_shapes.mjs',
    source: 'assets/maps/metropol_istanbul/*.svg (Mallframe resmi haritası birebir)',
    counts: { locations: shapes.length, missing: missing.length },
    shapes,
  };
  await writeFile(outPath, JSON.stringify(payload) + '\n', 'utf8');

  console.log(`[export_shapes] ${shapes.length}/${locations.length} konum poligonu yazıldı`);
  console.log(`[export_shapes] eksik: ${missing.length}${missing.length ? ' → ' + missing.slice(0, 10).join(', ') : ''}`);
  console.log(`[export_shapes] → ${outPath}`);
}

main().catch((e) => {
  console.error('[export_shapes] HATA:', e);
  process.exit(1);
});
