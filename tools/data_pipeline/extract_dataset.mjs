#!/usr/bin/env node
/**
 * INDOORNAV — Metropol İstanbul veri hattı
 * Adım 2: Gateway sayfasındaki gömülü JSON'u ayrıştırır ve normalize veri seti üretir.
 *
 * Kullanım:
 *   node tools/data_pipeline/extract_dataset.mjs
 *
 * Girdi:
 *   tools/data_pipeline/raw/metropol_map.html   (fetch_gateway.mjs çıktısı)
 *
 * Çıktılar:
 *   assets/maps/metropol_istanbul/floor_{p1,zemin,1kat,2kat}.svg
 *   assets/data/metropol_istanbul/{building,floors,categories,places,locations,
 *                                  node_bindings,dataset_metadata}.json
 *
 * Koordinat sistemi:
 *   - Origin: kat planının sol üst köşesi (SVG ile aynı, y aşağı doğru artar)
 *   - Normalize: x/3500, y/1500 → 0..1
 *   - Konum noktası: SVG element bbox merkezi
 *   - Eğri içeren poligonlarda bbox tüm kontrol noktalarından hesaplanır
 *     (precision: "approximate"); yalnız M/L/H/V/Z içerenler "exact"tir.
 *
 * Bu script tamamen offline çalışır (ağ isteği yoktur) ve deterministiktir.
 */

import { readFile, writeFile, mkdir } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const ROOT = join(__dirname, '..', '..');
const RAW = join(__dirname, 'raw', 'metropol_map.html');
const MAPS_DIR = join(ROOT, 'assets', 'maps', 'metropol_istanbul');
const DATA_DIR = join(ROOT, 'assets', 'data', 'metropol_istanbul');

const SOURCE = 'mallframe:gateway:s4SAJYqxl';
const SVG_W = 3500;
const SVG_H = 1500;

// ---------------------------------------------------------------- helpers

/** Sayfadan `const data = {...};` gömülü JSON'unu brace-sayımıyla çıkarır. */
function extractEmbeddedData(html) {
  const start = html.indexOf('const data = ');
  if (start < 0) throw new Error('`const data` bulunamadı');
  const jsonStart = html.indexOf('{', start);
  let depth = 0;
  let inStr = false;
  let esc = false;
  for (let i = jsonStart; i < html.length; i++) {
    const ch = html[i];
    if (inStr) {
      if (esc) esc = false;
      else if (ch === '\\') esc = true;
      else if (ch === '"') inStr = false;
      continue;
    }
    if (ch === '"') { inStr = true; continue; }
    if (ch === '{') depth++;
    else if (ch === '}') { depth--; if (depth === 0) return JSON.parse(html.slice(jsonStart, i + 1)); }
  }
  throw new Error('Gömülü JSON kapanamadı');
}

/** SVG path `d` özniteliğini ayrıştırır → { points, hasCurves } */
function parsePathD(d) {
  const tokens = d.match(/[MmLlHhVvCcSsQqTtAaZz]|-?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?/g) || [];
  const pts = [];
  let hasCurves = false;
  let cx = 0, cy = 0;
  let cmd = null;
  let i = 0;
  const num = () => parseFloat(tokens[i++]);
  while (i < tokens.length) {
    const t = tokens[i];
    if (/^[a-zA-Z]$/.test(t)) { cmd = t; i++; if (cmd === 'Z' || cmd === 'z') continue; continue; }
    if (!cmd) { i++; continue; }
    switch (cmd) {
      case 'M': cx = num(); cy = num(); pts.push([cx, cy]); cmd = 'L'; break;
      case 'm': cx += num(); cy += num(); pts.push([cx, cy]); cmd = 'l'; break;
      case 'L': cx = num(); cy = num(); pts.push([cx, cy]); break;
      case 'l': cx += num(); cy += num(); pts.push([cx, cy]); break;
      case 'H': cx = num(); pts.push([cx, cy]); break;
      case 'h': cx += num(); pts.push([cx, cy]); break;
      case 'V': cy = num(); pts.push([cx, cy]); break;
      case 'v': cy += num(); pts.push([cx, cy]); break;
      case 'C': { const x1 = num(), y1 = num(), x2 = num(), y2 = num(); cx = num(); cy = num(); pts.push([x1, y1], [x2, y2], [cx, cy]); hasCurves = true; break; }
      case 'c': { const x1 = cx + num(), y1 = cy + num(), x2 = cx + num(), y2 = cy + num(); cx += num(); cy += num(); pts.push([x1, y1], [x2, y2], [cx, cy]); hasCurves = true; break; }
      case 'S': case 'Q': { const x1 = num(), y1 = num(); cx = num(); cy = num(); pts.push([x1, y1], [cx, cy]); hasCurves = true; break; }
      case 's': case 'q': { const x1 = cx + num(), y1 = cy + num(); cx += num(); cy += num(); pts.push([x1, y1], [cx, cy]); hasCurves = true; break; }
      case 'T': cx = num(); cy = num(); pts.push([cx, cy]); hasCurves = true; break;
      case 't': cx += num(); cy += num(); pts.push([cx, cy]); hasCurves = true; break;
      case 'A': { num(); num(); num(); num(); num(); cx = num(); cy = num(); pts.push([cx, cy]); hasCurves = true; break; }
      case 'a': { num(); num(); num(); num(); num(); cx += num(); cy += num(); pts.push([cx, cy]); hasCurves = true; break; }
      default: i++;
    }
  }
  return { points: pts, hasCurves };
}

function bboxOfPoints(pts) {
  let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
  for (const [x, y] of pts) {
    if (x < minX) minX = x; if (x > maxX) maxX = x;
    if (y < minY) minY = y; if (y > maxY) maxY = y;
  }
  if (!isFinite(minX)) return null;
  return { x: minX, y: minY, width: maxX - minX, height: maxY - minY };
}

/** Shoelace (çaprazlar) yöntemiyle poligon alanı (SVG birim²) */
function polygonArea(pts) {
  if (pts.length < 3) return null;
  let a = 0;
  for (let i = 0; i < pts.length; i++) {
    const [x1, y1] = pts[i];
    const [x2, y2] = pts[(i + 1) % pts.length];
    a += x1 * y2 - x2 * y1;
  }
  return Math.abs(a / 2);
}

function attr(attrs, name) {
  const m = attrs.match(new RegExp('\\b' + name + '\\s*=\\s*"([^"]*)"'));
  return m ? m[1] : null;
}

function bboxOfShape(tag, attrs) {
  if (tag === 'rect') {
    const x = parseFloat(attr(attrs, 'x') ?? 0);
    const y = parseFloat(attr(attrs, 'y') ?? 0);
    const w = parseFloat(attr(attrs, 'width') ?? 0);
    const h = parseFloat(attr(attrs, 'height') ?? 0);
    if (w <= 0 && h <= 0) return null;
    return { x, y, width: w, height: h, curves: false, points: [[x, y], [x + w, y], [x + w, y + h], [x, y + h]] };
  }
  if (tag === 'circle') {
    const cx = parseFloat(attr(attrs, 'cx') ?? 0), cy = parseFloat(attr(attrs, 'cy') ?? 0);
    const r = parseFloat(attr(attrs, 'r') ?? 0);
    return { x: cx - r, y: cy - r, width: 2 * r, height: 2 * r, curves: false, points: null };
  }
  if (tag === 'ellipse') {
    const cx = parseFloat(attr(attrs, 'cx') ?? 0), cy = parseFloat(attr(attrs, 'cy') ?? 0);
    const rx = parseFloat(attr(attrs, 'rx') ?? 0), ry = parseFloat(attr(attrs, 'ry') ?? 0);
    return { x: cx - rx, y: cy - ry, width: 2 * rx, height: 2 * ry, curves: false, points: null };
  }
  if (tag === 'polygon' || tag === 'polyline') {
    const pts = (attr(attrs, 'points') ?? '')
      .trim().split(/[\s,]+/).map(Number)
      .reduce((acc, _n, idx, arr) => (idx % 2 === 0 ? [...acc, [arr[idx], arr[idx + 1]]] : acc), []);
    const bb = bboxOfPoints(pts);
    return bb ? { ...bb, curves: false, points: pts } : null;
  }
  if (tag === 'path') {
    const d = attr(attrs, 'd');
    if (!d) return null;
    const { points, hasCurves } = parsePathD(d);
    const bb = bboxOfPoints(points);
    return bb ? { ...bb, curves: hasCurves, points: hasCurves ? null : points } : null;
  }
  return null;
}

/** SVG metnindeki id'li tüm şekilleri tarar → Map<id, {tag,bbox,curves,area}> */
function scanSvgElements(svg) {
  const out = new Map();
  const shapeRe = /<(path|rect|circle|ellipse|polygon|polyline)\b([^>]*?)\/?>/g;
  let m;
  while ((m = shapeRe.exec(svg))) {
    const id = attr(m[2], 'id');
    if (!id || out.has(id)) continue;
    const bb = bboxOfShape(m[1], m[2]);
    if (bb) out.set(id, { tag: m[1], bbox: bb, curves: bb.curves, area: bb.curves || !bb.points ? null : polygonArea(bb.points) });
  }
  // <g id="..."> grupları: iç şekillerin bbox birleşimi + alan toplamı
  const gRe = /<g\b([^>]*)>/g;
  while ((m = gRe.exec(svg))) {
    const id = attr(m[1], 'id');
    if (!id || out.has(id)) continue;
    let depth = 1, end = svg.length;
    const scanRe = /<\/?g\b/g;
    scanRe.lastIndex = gRe.lastIndex;
    let cm;
    while ((cm = scanRe.exec(svg))) {
      if (cm[0] === '</g>') { depth--; if (!depth) { end = cm.index; break; } }
      else depth++;
    }
    const inner = svg.slice(gRe.lastIndex, end);
    let box = null, curves = false, areaSum = 0, hasArea = false;
    let sm;
    const innerRe = /<(path|rect|circle|ellipse|polygon|polyline)\b([^>]*?)\/?>/g;
    while ((sm = innerRe.exec(inner))) {
      const bb = bboxOfShape(sm[1], sm[2]);
      if (!bb) continue;
      curves = curves || bb.curves;
      if (!bb.curves && bb.points) { const a = polygonArea(bb.points); if (a != null) { areaSum += a; hasArea = true; } }
      box = box
        ? {
            x: Math.min(box.x, bb.x), y: Math.min(box.y, bb.y),
            width: Math.max(box.x + box.width, bb.x + bb.width) - Math.min(box.x, bb.x),
            height: Math.max(box.y + box.height, bb.y + bb.height) - Math.min(box.y, bb.y),
          }
        : { ...bb };
    }
    if (box) out.set(id, { tag: 'g', bbox: box, curves, area: hasArea ? areaSum : null });
  }
  return out;
}

const FLOOR_FILES = {
  '-3': { file: 'floor_p1.svg', floorId: 'metropol_floor_p1' },
  '-2': { file: 'floor_zemin.svg', floorId: 'metropol_floor_zemin' },
  '-1': { file: 'floor_1kat.svg', floorId: 'metropol_floor_1kat' },
  '0': { file: 'floor_2kat.svg', floorId: 'metropol_floor_2kat' },
};

/** Mallframe kategorisi → INDOORNAV yer tipi */
const CATEGORY_TO_PLACE_TYPE = {
  'Yeme/İçme': 'RESTAURANT',
  'Cafe': 'CAFE',
  'Market': 'MARKET',
  'Eğlence, Oyuncak': 'ENTERTAINMENT',
  'Oyuncak': 'ENTERTAINMENT',
  'Sanat/Eğlence': 'ENTERTAINMENT',
};

/** Hizmet adı → INDOORNAV yer tipi */
const SERVICE_TO_PLACE_TYPE = {
  'ATM': 'ATM',
  'Aile WC': 'RESTROOM',
  'Engelli WC': 'RESTROOM',
  'Bebek Bakım Odası': 'BABY_CARE',
  'Mescit': 'PRAYER_ROOM',
  'Danışma': 'INFORMATION',
  'Vale': 'VALET',
};

const SERVICE_DEFAULT_TYPE = 'SERVICE_POINT';
const STORE_DEFAULT_TYPE = 'STORE';

const clean = (s) => (s ?? '').toString().trim();

// ---------------------------------------------------------------- main

async function main() {
  console.log('[extract] Ham sayfa okunuyor…');
  const html = await readFile(RAW, 'utf8');
  const data = extractEmbeddedData(html);
  const mallCfgMatch = html.match(/const mall = (\{.*?\});\s*\n/s);
  const mallCfg = mallCfgMatch ? JSON.parse(mallCfgMatch[1]) : null;

  await mkdir(MAPS_DIR, { recursive: true });
  await mkdir(DATA_DIR, { recursive: true });

  // ---- 1) Katlar + SVG dosyaları
  const floors = [];
  const levelElements = new Map(); // floorNo → Map<elemId, shape>
  for (const lvl of data.levels ?? []) {
    const conf = FLOOR_FILES[String(lvl.no)];
    if (!conf) throw new Error(`Bilinmeyen kat no: ${lvl.no}`);
    const svg = lvl.map?.svg ?? '';
    await writeFile(join(MAPS_DIR, conf.file), svg, 'utf8');
    levelElements.set(lvl.no, scanSvgElements(svg));
    floors.push({
      floorId: conf.floorId,
      externalId: lvl.id,
      buildingId: 'metropol_istanbul',
      levelNo: lvl.no,
      name: clean(lvl.name),
      mapAsset: `assets/maps/metropol_istanbul/${conf.file}`,
      width: SVG_W,
      height: SVG_H,
      viewBox: `0 0 ${SVG_W} ${SVG_H}`,
      metersPerUnit: null, // Aşama 2b kalibrasyonu (bkz. data_collection_plan.md §4)
      locationCount: (lvl.locations ?? []).length,
      source: SOURCE,
      verificationStatus: 'verified',
    });
    console.log(`[extract]   ${clean(lvl.name)} (${lvl.no}) → ${conf.file} (${(svg.length / 1024).toFixed(0)} KB, ${(lvl.locations ?? []).length} konum)`);
  }

  // ---- 2) Kategoriler
  const categories = (data.categories ?? []).map((c) => ({
    categoryId: c.id,
    name: clean(c.name),
    isSubcategory: !!c.isSubcategory,
    parentCategoryId: c.parentCategory ?? null,
    source: SOURCE,
    verificationStatus: 'verified',
  }));

  // ---- 3) Yerler: mağazalar + hizmetler
  const catById = new Map(categories.map((c) => [c.categoryId, c]));

  // location_id → [{ placeId, placeType }] eşlemeleri (aynı konum birden fazla
  // hizmet tarafından paylaşılabilir — örn. KE2_info_01: Danışma + Bebek Arabası
  // + Engelli Sandalyesi)
  const locToPlace = new Map();
  const places = [];

  const addLocPlace = (locId, placeId, placeType) => {
    if (!locToPlace.has(locId)) locToPlace.set(locId, []);
    const arr = locToPlace.get(locId);
    if (!arr.some((x) => x.placeId === placeId)) arr.push({ placeId, placeType });
  };

  for (const st of data.stores ?? []) {
    const catIds = (st.categories ?? []).map((c) => c.s);
    const catNames = catIds.map((id) => catById.get(id)?.name).filter(Boolean);
    const primaryCat = catNames[0];
    const placeType = CATEGORY_TO_PLACE_TYPE[primaryCat] ?? STORE_DEFAULT_TYPE;
    const locationIds = [];
    const floorNos = [];
    const nodeIds = [];
    for (const sl of st.store_locations ?? []) {
      locationIds.push(sl.location_id);
      const lvl = floors.find((f) => f.externalId === sl.location_floorid);
      if (lvl) floorNos.push(lvl.levelNo);
      for (const n of sl.location_belongs_to_nodes ?? []) if (!nodeIds.includes(n)) nodeIds.push(n);
    }
    const placeId = `place_${st._id}`;
    for (const locId of locationIds) addLocPlace(locId, placeId, placeType);
    const uniqueFloorNos = [...new Set(floorNos)].sort((a, b) => a - b);
    places.push({
      placeId,
      externalId: st._id,
      slug: clean(st.slug ?? st.store_slug),
      name: clean(st.name),
      placeType,
      categoryIds: catIds,
      categoryNames: catNames,
      logoUrl: st.logo || null,
      facadeUrl: st.facade || null,
      web: clean(st.web) || null,
      phone: clean(st.phone) || null,
      email: clean(st.email) || null,
      locationIds,
      floorNos: uniqueFloorNos,
      nodeIds,
      isEntertainment: !!st.is_entertainment,
      isSoon: !!st.is_soon,
      source: SOURCE,
      verificationStatus: 'verified',
    });
  }

  for (const sv of data.services ?? []) {
    const locationIds = (sv.locations ?? []).map((l) => l.s);
    const placeType = SERVICE_TO_PLACE_TYPE[clean(sv.name)] ?? SERVICE_DEFAULT_TYPE;
    const placeId = `place_${sv._id}`;
    for (const locId of locationIds) addLocPlace(locId, placeId, placeType);
    places.push({
      placeId,
      externalId: sv._id,
      slug: clean(sv.slug),
      name: clean(sv.name),
      placeType,
      categoryIds: [],
      categoryNames: [],
      logoUrl: sv.image ?? null,
      facadeUrl: null,
      web: null,
      phone: null,
      email: null,
      locationIds,
      floorNos: [...new Set((sv.floor_numbers ?? []).map((f) => parseInt(f.s, 10)))].sort((a, b) => a - b),
      nodeIds: [], // hizmetlerin düğüm bağlantısı Mallframe verisinde yok
      description: sv.description ?? null,
      source: SOURCE,
      verificationStatus: locationIds.length ? 'verified' : 'partial', // konumsuz hizmetler
    });
  }

  // ---- 4) Konumlar (level.locations yetkili liste; konum ID bazında tekilleştirilir —
  //         aynı fiziksel nokta birden fazla hizmetin listesinde tekrar edebilir)
  const locations = [];
  const seenLocationIds = new Set();
  let geoMissing = 0;
  let rawEntries = 0;
  let sharedLocations = 0;
  for (const lvl of data.levels ?? []) {
    const elems = levelElements.get(lvl.no);
    const conf = FLOOR_FILES[String(lvl.no)];
    for (const loc of lvl.locations ?? []) {
      rawEntries++;
      const id = loc.id;
      if (seenLocationIds.has(id)) continue; // ikinci/üçüncü tekrar — atla
      seenLocationIds.add(id);
      let shape = elems.get(id) ?? elems.get(`rect_${id}`);
      let via = shape ? (elems.get(id) ? 'direct' : 'rect_') : null;
      if (!shape) {
        // alternatif: bazı id'ler "_1_" sonekiyle çiziliyor (ör. KE1_store_67_1_)
        for (const suffix of ['_1_', '_2_']) {
          shape = elems.get(id + suffix);
          if (shape) { via = 'suffix' + suffix; break; }
        }
      }
      const binds = locToPlace.get(id) ?? [];
      if (binds.length > 1) sharedLocations++;
      let bbox = null, center = null, normalized = null, precision = null, svgTag = null;
      if (shape) {
        bbox = shape.bbox;
        center = { x: bbox.x + bbox.width / 2, y: bbox.y + bbox.height / 2 };
        normalized = { x: +(center.x / SVG_W).toFixed(6), y: +(center.y / SVG_H).toFixed(6) };
        precision = shape.curves ? 'approximate' : 'exact';
        svgTag = shape.tag;
      } else {
        geoMissing++;
      }
      locations.push({
        locationId: id,
        buildingId: 'metropol_istanbul',
        floorId: conf.floorId,
        floorNo: lvl.no,
        locationType: loc.type === 'service' ? 'service' : 'store',
        placeIds: binds.map((b) => b.placeId),
        placeId: binds[0]?.placeId ?? null, // geriye uyumluluk: birincil yer
        placeType: binds[0]?.placeType ?? (loc.type === 'service' ? 'SERVICE_POINT' : 'STORE'),
        title: clean(loc.title),
        svgElement: svgTag,
        svgMatch: via,
        curves: shape ? !!shape.curves : null,
        polygonAreaUnits2: shape?.area != null ? +shape.area.toFixed(1) : null,
        bbox: bbox ? { x: +bbox.x.toFixed(2), y: +bbox.y.toFixed(2), width: +bbox.width.toFixed(2), height: +bbox.height.toFixed(2) } : null,
        center: center ? { x: +center.x.toFixed(2), y: +center.y.toFixed(2) } : null,
        normalized,
        precision,
        source: SOURCE,
        verificationStatus: shape ? 'verified' : 'partial',
      });
    }
  }

  // ---- 5) Düğüm bağları (mağaza konumları → graf düğümleri)
  const nodeMap = new Map();
  for (const st of data.stores ?? []) {
    for (const sl of st.store_locations ?? []) {
      const lvl = floors.find((f) => f.externalId === sl.location_floorid);
      for (const n of sl.location_belongs_to_nodes ?? []) {
        if (!nodeMap.has(n)) nodeMap.set(n, { nodeId: n, floorNo: lvl?.levelNo ?? null, locationIds: [], hasCoordinates: false, x: null, y: null });
        const entry = nodeMap.get(n);
        if (!entry.locationIds.includes(sl.location_id)) entry.locationIds.push(sl.location_id);
      }
    }
  }
  const nodeBindings = [...nodeMap.values()].sort((a, b) => a.nodeId.localeCompare(b.nodeId));

  // ---- 6) Bina
  const mall = data.mall ?? {};
  const building = {
    buildingId: 'metropol_istanbul',
    externalId: mall._id ?? 'ny-K4XUKeG',
    gatewayId: mallCfg?._id ?? 's4SAJYqxl',
    name: 'Metropol İstanbul AVM',
    nameMallframe: clean(mall.name) || 'Metropol Mall',
    address: 'Atatürk Mahallesi Ataşehir Bulvarı, Ertuğrul Gazi Sokak, 34758 Ataşehir/İstanbul',
    phone: clean(mall.phone) || '0850 255 25 52',
    email: clean(mall.mail) || 'info@metropolistanbul.com',
    latitude: mall.latitude ? parseFloat(mall.latitude) : null,
    longitude: mall.longitude ? parseFloat(mall.longitude) : null,
    openingHours: '10:00-22:00',
    transport: {
      metro: 'M5 (Üsküdar/Samandıra)',
      buses: ['13', '19EK', '10A', '14ŞB', '16M', '19E'],
    },
    social: mall.social ?? null,
    source: `${SOURCE} + metropolistanbul.com/iletisim`,
    verificationStatus: 'verified',
    dataUpdatedAt: mallCfg?.updatedAt ?? null,
  };

  // ---- 7) Metadata
  const metadata = {
    datasetId: 'metropol_istanbul',
    generatedAt: new Date().toISOString(),
    generator: 'tools/data_pipeline/extract_dataset.mjs',
    sourcePage: 'https://map-gateway.mallframe.com/tr/malls/s4SAJYqxl/v2/map',
    sourceMallUpdatedAt: mallCfg?.updatedAt ?? null,
    source: SOURCE,
    crossCheckedWith: ['https://www.metropolistanbul.com/magazalar', 'https://www.metropolistanbul.com/hizmetler'],
    counts: {
      floors: floors.length,
      categories: categories.length,
      places: places.length,
      stores: places.filter((p) => !p.placeType.startsWith('SERVICE') && !['RESTROOM', 'ATM', 'BABY_CARE', 'PRAYER_ROOM', 'INFORMATION', 'VALET'].includes(p.placeType)).length,
      services: places.length - places.filter((p) => !['SERVICE_POINT', 'RESTROOM', 'ATM', 'BABY_CARE', 'PRAYER_ROOM', 'INFORMATION', 'VALET'].includes(p.placeType)).length,
      rawLocationEntries: rawEntries,
      locations: locations.length,
      sharedLocations,
      locationsWithGeometry: locations.length - geoMissing,
      locationsWithoutGeometry: geoMissing,
      nodeBindings: nodeBindings.length,
    },
    coordinateSystem: {
      origin: 'top-left of floor plan (SVG uyumlu, y aşağı)',
      normalization: 'x/3500, y/1500 → 0..1',
      svgUnits: { width: SVG_W, height: SVG_H },
      metersPerUnit: null,
    },
    verificationSummary: {
      rule: 'Kaynağı doğrulanamayan veri veri setine girmez (bkz. docs/data_sources.md)',
      partialItems: locations.filter((l) => l.verificationStatus === 'partial').map((l) => l.locationId),
    },
    license: 'Veri City Partners / Mallframe mülkiyetinde; akademik amaçlı işlenmiştir (docs/data_sources.md §6)',
  };

  // ---- yazma
  const writeJson = (name, obj) =>
    writeFile(join(DATA_DIR, name), JSON.stringify(obj, null, 2) + '\n', 'utf8');

  await writeJson('building.json', building);
  await writeJson('floors.json', floors);
  await writeJson('categories.json', categories);
  await writeJson('places.json', places);
  await writeJson('locations.json', locations);
  await writeJson('node_bindings.json', nodeBindings);
  await writeJson('dataset_metadata.json', metadata);

  console.log('[extract] Özet:');
  console.log(`  katlar: ${floors.length}, kategoriler: ${categories.length}`);
  console.log(`  yerler: ${places.length} (mağaza ${metadata.counts.stores} + hizmet ${metadata.counts.services})`);
  console.log(`  konumlar: ${locations.length} (geometrili ${locations.length - geoMissing}, geometrisiz ${geoMissing})`);
  console.log(`  düğüm bağları: ${nodeBindings.length}`);
  if (geoMissing) {
    console.log('  ⚠ geometrisiz konumlar:');
    for (const l of locations.filter((x) => !x.bbox)) console.log(`     - ${l.locationId} (${l.title || 'isimsiz'})`);
  }
  console.log('[extract] Bitti.');
}

main().catch((e) => {
  console.error('[extract] HATA:', e);
  process.exit(1);
});
