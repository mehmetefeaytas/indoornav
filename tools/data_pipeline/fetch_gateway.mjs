#!/usr/bin/env node
/**
 * INDOORNAV — Metropol İstanbul veri hattı
 * Adım 1: Mallframe harita gateway sayfasını indirir.
 *
 * Kullanım:
 *   node tools/data_pipeline/fetch_gateway.mjs
 *
 * Çıktı:
 *   tools/data_pipeline/raw/metropol_map.html   (~755 KB)
 *
 * Not: Sayfa herkese açık bir web sayfasıdır; normal tarayıcı isteğiyle
 * (User-Agent ile) indirilir. Yalnızca bir kerelik/veri güncelleme
 * amacıyla çalıştırılmalıdır.
 */

import { writeFile, mkdir } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const RAW_DIR = join(__dirname, 'raw');
const OUT_FILE = join(RAW_DIR, 'metropol_map.html');

// Resmî sitedeki iframe URL'si (302 ile v2 sayfasına yönlenir; fetch redirect'i takip eder)
const GATEWAY_URL =
  'https://map-gateway.mallframe.com/tr/s4SAJYqxl/ny-K4XUKeG/map/adidas';

const UA =
  'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 ' +
  '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';

async function main() {
  console.log(`[fetch] ${GATEWAY_URL}`);
  const res = await fetch(GATEWAY_URL, {
    headers: { 'User-Agent': UA, Accept: 'text/html' },
    redirect: 'follow',
  });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  const html = await res.text();
  if (!html.includes('const data = ')) {
    throw new Error('Sayfa indirildi ancak gömülü veri bulunamadı (yapı değişmiş olabilir).');
  }
  await mkdir(RAW_DIR, { recursive: true });
  await writeFile(OUT_FILE, html, 'utf8');
  console.log(`[fetch] OK → ${OUT_FILE} (${(html.length / 1024).toFixed(0)} KB)`);
  console.log(
    `[fetch] Veri sürümü: ${/updatedAt\\":\\"([^\\"]+)/.exec(html)?.[1] ?? 'bilinmiyor'}`
  );
}

main().catch((e) => {
  console.error('[fetch] HATA:', e.message);
  process.exit(1);
});
