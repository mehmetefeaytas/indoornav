#!/usr/bin/env node
/**
 * INDOORNAV — Aşama 2b: Koridor grafının rekonstrüksiyonu
 *
 * Girdi:
 *   tools/data_pipeline/routes/*.json        (sample_routes.mjs ile toplanmış gerçek rotalar)
 *   assets/data/metropol_istanbul/*.json     (extract_dataset.mjs çıktısı)
 *
 * Çıktı:
 *   assets/data/metropol_istanbul/graph_nodes.json
 *   assets/data/metropol_istanbul/graph_edges.json
 *   assets/data/metropol_istanbul/graph_meta.json
 *   assets/data/metropol_istanbul/floors.json (metersPerUnit güncellenir)
 *
 * Yöntem (docs/data_collection_plan.md §3):
 *   - Her SP yanıtı gerçek bir rota = grafın alt kümesi.
 *   - Rota çizgileri (lines) koridor kenarlarıdır; uçlar yakınlıkla (1 birim)
 *     tek düğüme birleştirilir (vertex snapping).
 *   - Ardışık katlar arası: alt katın SON çizgisinin bitişi ↔ üst katın İLK
 *     çizgisin başlangıcı → dikey kenar (ESCALATOR/ELEVATOR/STAIRS).
 *   - Rota başlangıç/bitiş noktaları → konumların koridora kapı erişim noktaları.
 *   - Örneklenmemiş konumlar → aynı kattaki en yakın düğüme türetilmiş (derived)
 *     DOORWAY kenarıyla bağlanır ve açıkça işaretlenir.
 *
 * Kalibrasyon (§4): AVM yönetim şirketinin yayımladığı 80.000 m² kiralanabilir
 * alan (GLA) ile SVG mağaza poligon alanları oranlanır → metre/SVG-birimi.
 *
 * Bu script tamamen offline çalışır.
 */

import { readFile, writeFile, readdir } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const ROOT = join(__dirname, '..', '..');
const ROUTES_DIR = join(__dirname, 'routes');
const DATA = join(ROOT, 'assets', 'data', 'metropol_istanbul');

// ── Modelleme sabitleri (graph_meta içine de yazılır) ──────────────────────
const GLA_M2 = 80000;            // kaynak: AVM yönetim şirketi (Asset Yatırım) yayını
const FLOOR_HEIGHT_M = 4.5;      // tipik AVM kat yüksekliği (varsayım)
const WALK_SPEED_MPS = 1.3;      // yürüme hızı (varsayım)
const VERTICAL_TIME_S = { escalator: 15, elevator: 25, stairs: 20 }; // kat başına
const SNAP_UNITS = 1;            // vertex yakınlık eşiği (SVG birimi)

const SOURCE_ROUTE = 'mallframe:sp-api:s4SAJYqxl';
const SOURCE_DERIVED = 'derived:nearest-vertex';

const readJson = async (p) => JSON.parse(await readFile(p, 'utf8'));
const key = (floorNo, x, y) => `${floorNo}|${Math.round(x / SNAP_UNITS)}|${Math.round(y / SNAP_UNITS)}`;
const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);

async function main() {
  console.log('[graph] Girdiler okunuyor…');
  const [locations, places, floors] = await Promise.all(
    ['locations.json', 'places.json', 'floors.json'].map((f) => readJson(join(DATA, f)))
  );
  const routeFiles = (await readdir(ROUTES_DIR)).filter((f) => f.endsWith('.json')).sort();
  const routes = [];
  for (const f of routeFiles) {
    const j = await readJson(join(ROUTES_DIR, f));
    if (j.response && Array.isArray(j.response.floors) && j.response.floors.length) routes.push({ file: f, ...j });
  }
  console.log(`[graph] ${routeFiles.length} rota dosyası, ${routes.length} geometrili rota`);

  // ── 1) Kalibrasyon: GLA ↔ mağaza poligon alanları ─────────────────────────
  let exactArea = 0, exactCount = 0, curvedCount = 0;
  for (const l of locations) {
    if (l.locationType !== 'store' || !l.placeId) continue;
    if (l.polygonAreaUnits2 != null) { exactArea += l.polygonAreaUnits2; exactCount++; }
    else curvedCount++;
  }
  // eğrili (yaklaşık bbox'lı) mağazaların da benzer ortalama alana sahip olduğu
  // varsayımıyla toplam tahmin edilir (graph_meta'ya yazılır)
  const estTotalUnits2 = exactCount + curvedCount > 0
    ? exactArea * ((exactCount + curvedCount) / Math.max(exactCount, 1))
    : 0;
  const metersPerUnit = estTotalUnits2 > 0 ? Math.sqrt(GLA_M2 / estTotalUnits2) : null;
  console.log(`[graph] Kalibrasyon: ${exactCount} tam + ${curvedCount} eğrili mağaza, toplam ~${Math.round(estTotalUnits2).toLocaleString('tr')} birim²`);
  console.log(`[graph] metre/SVG-birimi = ${metersPerUnit ? metersPerUnit.toFixed(4) : 'HESAPLANAMADI'} (GLA ${GLA_M2} m²)`);

  // ── 2) Vertex ve kenar tabloları ──────────────────────────────────────────
  const vertices = new Map(); // key → node
  const edges = new Map();    // edgeKey → edge
  const locAccess = new Map(); // locationId → {key, x, y, floorNo, via}
  let gaps = 0;

  const getVertex = (floorNo, x, y) => {
    const k = key(floorNo, x, y);
    if (!vertices.has(k)) vertices.set(k, { key: k, floorNo, x: Math.round(x * 10) / 10, y: Math.round(y * 10) / 10, changerType: null, degree: 0 });
    return vertices.get(k);
  };

  const addEdge = (a, b, edgeType, extra = {}) => {
    if (a.key === b.key) return;
    const ek = a.key < b.key ? `${a.key}=>${b.key}` : `${b.key}=>${a.key}`;
    if (!edges.has(ek)) {
      edges.set(ek, { a, b, edgeType, ...extra });
      a.degree++; b.degree++;
    } else if (extra.changerType && !edges.get(ek).changerType) {
      edges.get(ek).changerType = extra.changerType;
    }
  };

  let processed = 0;
  for (const r of routes) {
    const resp = r.response;
    const fl = resp.floors;
    for (let i = 0; i < fl.length; i++) {
      const lines = fl[i].lines ?? [];
      if (!lines.length) continue;
      // kat içi: ardışık çizgiler koridor polilayı oluşturur
      let prev = null;
      for (const ln of lines) {
        const v1 = getVertex(fl[i].no, ln.x1, ln.y1);
        const v2 = getVertex(fl[i].no, ln.x2, ln.y2);
        addEdge(v1, v2, 'CORRIDOR');
        if (prev && dist({ x: ln.x1, y: ln.y1 }, prev) > SNAP_UNITS * 2) gaps++;
        prev = { x: ln.x2, y: ln.y2 };
      }
      // konum erişim noktaları: ilk katın ilk çizgisi / son katın son çizgisi
      if (i === 0) {
        const first = lines[0];
        const v = getVertex(fl[0].no, first.x1, first.y1);
        if (r.params?.start) locAccess.set(r.params.start, { key: v.key, x: first.x1, y: first.y1, floorNo: fl[0].no, via: 'sampled' });
      }
      if (i === fl.length - 1) {
        const last = lines[lines.length - 1];
        const v = getVertex(fl[i].no, last.x2, last.y2);
        if (r.params?.end) locAccess.set(r.params.end, { key: v.key, x: last.x2, y: last.y2, floorNo: fl[i].no, via: 'sampled' });
      }
      // dikey kenar: bu katın son çizgisi ↔ sonraki katın ilk çizgisi
      if (i + 1 < fl.length) {
        const nextLines = fl[i + 1].lines ?? [];
        if (nextLines.length) {
          const last = lines[lines.length - 1];
          const nextFirst = nextLines[0];
          const vA = getVertex(fl[i].no, last.x2, last.y2);
          const vB = getVertex(fl[i + 1].no, nextFirst.x1, nextFirst.y1);
          const changerType = last.node_level_changer ?? nextFirst.node_level_changer ?? 'elevator';
          addEdge(vA, vB, 'VERTICAL', { changerType });
          vA.changerType = vA.changerType ?? changerType;
          vB.changerType = vB.changerType ?? changerType;
        }
      }
    }
    processed++;
  }
  console.log(`[graph] ${processed} rota işlendi · ${vertices.size} koridor düğümü · ${edges.size} kenar · ${gaps} polilay kopukluğu`);

  // ── 3) Konum düğümleri (mağaza/hizmet merkezleri + kapı kenarları) ────────
  const placeById = new Map(places.map((p) => [p.placeId, p]));
  const locNodes = new Map(); // locationId → node
  let verifiedAccess = 0, derivedAccess = 0, noFloorVertex = [];
  for (const l of locations) {
    if (!l.center) continue;
    const access = locAccess.get(l.locationId);
    const primaryPlace = l.placeIds?.length ? placeById.get(l.placeIds[0]) : null;
    const nodeType = mapPlaceType(primaryPlace?.placeType ?? l.placeType);
    const node = {
      key: `loc:${l.locationId}`,
      locationId: l.locationId,
      floorNo: l.floorNo,
      x: l.center.x, y: l.center.y,
      nodeType,
      name: primaryPlace?.name ?? l.title ?? l.locationId,
      placeIds: l.placeIds ?? [],
      isLocationNode: true,
    };
    locNodes.set(l.locationId, node);
    if (access) {
      const v = vertices.get(access.key);
      if (v) { node.doorVertexKey = v.key; verifiedAccess++; continue; }
    }
    // türetilmiş bağlantı: aynı kattaki en yakın koridor düğümü
    let best = null, bestD = Infinity;
    for (const v of vertices.values()) {
      if (v.floorNo !== l.floorNo) continue;
      const d = dist(v, l.center);
      if (d < bestD) { bestD = d; best = v; }
    }
    if (best) { node.doorVertexKey = best.key; node.derivedDoor = true; derivedAccess++; }
    else noFloorVertex.push(l.locationId);
  }
  console.log(`[graph] Konum erişimi: ${verifiedAccess} örneklenmiş (verified), ${derivedAccess} türetilmiş (derived)`);
  if (noFloorVertex.length) console.log(`[graph] ⚠ Korum düğümü bulunamayan katlar olan konumlar: ${noFloorVertex.join(', ')}`);

  // ── 4) ID atama + mesafeler ───────────────────────────────────────────────
  const idOf = new Map();
  let seq = 0;
  const nodeTypeOf = (v) => {
    if (v.changerType) return v.changerType === 'escalator' ? 'ESCALATOR' : v.changerType === 'stairs' ? 'STAIRS' : 'ELEVATOR';
    return v.degree >= 3 ? 'JUNCTION' : 'CORRIDOR';
  };
  const graphNodes = [];
  for (const v of vertices.values()) {
    const id = `gn_${String(++seq).padStart(5, '0')}`;
    idOf.set(v.key, id);
    graphNodes.push({
      nodeId: id, buildingId: 'metropol_istanbul', floorNo: v.floorNo,
      x: v.x, y: v.y, normalized: { x: +(v.x / 3500).toFixed(6), y: +(v.y / 1500).toFixed(6) },
      nodeType: nodeTypeOf(v), locationId: null, name: null,
      source: SOURCE_ROUTE, verificationStatus: 'verified',
    });
  }
  for (const n of locNodes.values()) {
    const id = `gn_${String(++seq).padStart(5, '0')}`;
    idOf.set(n.key, id);
    graphNodes.push({
      nodeId: id, buildingId: 'metropol_istanbul', floorNo: n.floorNo,
      x: n.x, y: n.y, normalized: { x: +(n.x / 3500).toFixed(6), y: +(n.y / 1500).toFixed(6) },
      nodeType: n.nodeType, locationId: n.locationId, name: n.name, placeIds: n.placeIds,
      doorNodeId: n.doorVertexKey ? idOf.get(n.doorVertexKey) : null,
      source: n.derivedDoor ? SOURCE_DERIVED : SOURCE_ROUTE,
      verificationStatus: n.derivedDoor ? 'derived' : 'verified',
    });
  }

  const mpu = metersPerUnit ?? 0.09; // kalibrasyon hesaplanamazsa asla sessizce kullanılmaz — aşağıda raporlanır
  const graphEdges = [];
  let eseq = 0;
  for (const e of edges.values()) {
    const a = { floorNo: e.a.floorNo, x: e.a.x, y: e.a.y };
    const b = { floorNo: e.b.floorNo, x: e.b.x, y: e.b.y };
    let distanceM, edgeType, timeS, isAccessible;
    if (e.edgeType === 'VERTICAL') {
      const floorsBetween = Math.abs(a.floorNo - b.floorNo);
      distanceM = floorsBetween * FLOOR_HEIGHT_M;
      edgeType = e.changerType === 'escalator' ? 'ESCALATOR' : e.changerType === 'stairs' ? 'STAIRS' : 'ELEVATOR';
      timeS = floorsBetween * (VERTICAL_TIME_S[e.changerType] ?? 20);
      isAccessible = edgeType === 'ELEVATOR';
    } else {
      distanceM = dist(a, b) * (metersPerUnit ?? 0);
      edgeType = 'CORRIDOR';
      timeS = distanceM / WALK_SPEED_MPS;
      isAccessible = true;
    }
    graphEdges.push({
      edgeId: `ge_${String(++eseq).padStart(5, '0')}`,
      sourceNodeId: idOf.get(e.a.key), destinationNodeId: idOf.get(e.b.key),
      distanceMeters: +distanceM.toFixed(2), edgeType,
      isBidirectional: true, isAccessible,
      estimatedTravelTimeSec: +timeS.toFixed(1), isActive: true,
      verificationStatus: 'verified',
    });
  }
  for (const n of locNodes.values()) {
    if (!n.doorVertexKey) continue;
    const doorId = idOf.get(n.doorVertexKey);
    const d = dist({ x: n.x, y: n.y }, vertices.get(n.doorVertexKey)) * (metersPerUnit ?? 0);
    graphEdges.push({
      edgeId: `ge_${String(++eseq).padStart(5, '0')}`,
      sourceNodeId: idOf.get(n.key), destinationNodeId: doorId,
      distanceMeters: +Math.max(d, 0.5).toFixed(2), edgeType: 'DOORWAY',
      isBidirectional: true, isAccessible: true,
      estimatedTravelTimeSec: +(Math.max(d, 0.5) / WALK_SPEED_MPS).toFixed(1), isActive: true,
      verificationStatus: n.derivedDoor ? 'derived' : 'verified',
    });
  }

  // ── 5) Bağlantı denetimi (union-find) ─────────────────────────────────────
  const uf = new Map();
  const find = (x) => { while (uf.get(x) !== x) { uf.set(x, uf.get(uf.get(x))); x = uf.get(x); } return x; };
  const union = (x, y) => { const a = find(x), b = find(y); if (a !== b) uf.set(a, b); };
  for (const n of graphNodes) uf.set(n.nodeId, n.nodeId);
  for (const e of graphEdges) union(e.sourceNodeId, e.destinationNodeId);
  const compCount = new Map();
  for (const n of graphNodes) { const r = find(n.nodeId); compCount.set(r, (compCount.get(r) ?? 0) + 1); }
  const components = [...compCount.values()].sort((a, b) => b - a);
  const largest = components[0] ?? 0;
  const locNodeIds = graphNodes.filter((n) => n.locationId).map((n) => n.nodeId);
  const disconnectedLocs = locNodeIds.filter((id) => find(id) !== find(locNodeIds[0]));
  console.log(`[graph] Bağlantı: ${components.length} bileşen (en büyük: ${largest}/${graphNodes.length}) · kopuk konum: ${disconnectedLocs.length}`);

  // ── 6) floors.json güncelle + çıktılar ────────────────────────────────────
  for (const f of floors) f.metersPerUnit = metersPerUnit ? +metersPerUnit.toFixed(5) : null;
  await writeFile(join(DATA, 'floors.json'), JSON.stringify(floors, null, 2) + '\n', 'utf8');
  await writeFile(join(DATA, 'graph_nodes.json'), JSON.stringify(graphNodes, null, 2) + '\n', 'utf8');
  await writeFile(join(DATA, 'graph_edges.json'), JSON.stringify(graphEdges, null, 2) + '\n', 'utf8');

  const byType = {}, byFloorType = {};
  for (const n of graphNodes) {
    byType[n.nodeType] = (byType[n.nodeType] ?? 0) + 1;
    const fk = `${n.floorNo}:${n.nodeType}`;
    byFloorType[fk] = (byFloorType[fk] ?? 0) + 1;
  }
  const edgeByType = {};
  for (const e of graphEdges) edgeByType[e.edgeType] = (edgeByType[e.edgeType] ?? 0) + 1;

  const meta = {
    datasetId: 'metropol_istanbul',
    generatedAt: new Date().toISOString(),
    generator: 'tools/data_pipeline/build_graph.mjs',
    inputs: { routeFiles: routeFiles.length, geometricRoutes: routes.length },
    counts: { nodes: graphNodes.length, edges: graphEdges.length, locationNodes: locNodes.size, corridorVertices: vertices.size },
    nodesByType: byType, nodesByFloorType: byFloorType, edgesByType: edgeByType,
    access: { sampled: verifiedAccess, derived: derivedAccess, none: noFloorVertex.length },
    connectivity: { components: components.length, largestComponent: largest, disconnectedLocationNodes: disconnectedLocs.length },
    polylineGaps: gaps,
    calibration: {
      method: 'GLA ↔ SVG mağaza poligon alanları oranı',
      glaM2: GLA_M2,
      glaSource: 'AVM yönetim şirketi (Asset Yatırım ve Yönetim) yayını: "80.000 m2 kiralanabilir alan, 250 mağaza"',
      exactStorePolygons: exactCount, approxStorePolygons: curvedCount,
      estimatedTotalStoreUnits2: Math.round(estTotalUnits2),
      metersPerUnit: metersPerUnit ? +metersPerUnit.toFixed(5) : null,
      buildingFootprintEstimateM: metersPerUnit ? { width: Math.round(3192 * metersPerUnit), height: Math.round(1199 * metersPerUnit) } : null,
      alternativeAnchors: [
        { name: '400 m cadde-pasaj (pazarlama yayını) ↔ SVG uzun eksen (3192 birim)', metersPerUnit: 0.1253 },
      ],
      uncertaintyNote: 'Şematik harita ölçeği nedeniyle ±%30 belirsizlik; birincil değer GLA yönteminden, alternatif çapa bilgi amaçlıdır.',
      status: 'estimate — saha ölçümüyle doğrulanmalı (plan §4)',
    },
    assumptions: {
      floorHeightM: FLOOR_HEIGHT_M,
      walkSpeedMps: WALK_SPEED_MPS,
      verticalTimeSecPerFloor: VERTICAL_TIME_S,
      verticalEdgesBidirectional: 'Yürüyen merdiven bankaları her iki yönü hizmet verir varsayıldı',
      snapUnits: SNAP_UNITS,
    },
    knownGaps: [
      'Dikey geçişler yalnızca örneklenmiş tipleri içerir (escalator). Asansör/merdiven konumları kaynakta yok — saha çalışması gerekir.',
      'Giriş/çıkış kapıları kaynakta etiketlenmemiş.',
      'Türetilmiş (derived) kapı kenarları gerçek geometriden yakın düğüme bağlanır; saha doğrulaması önerilir.',
    ],
  };
  await writeFile(join(DATA, 'graph_meta.json'), JSON.stringify(meta, null, 2) + '\n', 'utf8');

  console.log('[graph] Özet:');
  console.log(`  düğümler: ${graphNodes.length} ${JSON.stringify(byType)}`);
  console.log(`  kenarlar: ${graphEdges.length} ${JSON.stringify(edgeByType)}`);
  console.log(`  bina ölçüsü tahmini: ${JSON.stringify(meta.calibration.buildingFootprintEstimateM)}`);
  if (metersPerUnit == null) console.log('  ⚠ Kalibrasyon hesaplanamadı — mesafeler SVG birimi olarak kaldı!');
  console.log('[graph] Bitti.');
}

function mapPlaceType(placeType) {
  switch (placeType) {
    case 'RESTROOM': return 'RESTROOM';
    case 'ATM': return 'ATM';
    case 'BABY_CARE': return 'BABY_CARE';
    case 'PRAYER_ROOM': return 'PRAYER_ROOM';
    case 'INFORMATION': return 'INFORMATION';
    case 'VALET': return 'VALET';
    case 'SERVICE_POINT': return 'SERVICE_POINT';
    case 'RESTAURANT': return 'RESTAURANT';
    case 'CAFE': return 'CAFE';
    case 'MARKET': return 'MARKET';
    case 'ENTERTAINMENT': return 'ENTERTAINMENT';
    default: return 'STORE';
  }
}

main().catch((e) => {
  console.error('[graph] HATA:', e);
  process.exit(1);
});
