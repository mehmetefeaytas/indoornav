#!/usr/bin/env node
/**
 * download_logos.mjs
 *
 * places.json içindeki resmi `logoUrl` alanlarını derleme zamanında indirir,
 * yeniden boyutlandırır ve uygulama paketine gömer. Böylece uygulama çalışma
 * zamanında HİÇ ağ isteği yapmaz (brief: offline zorunlu).
 *
 * - Kaynak: places.json (Mallframe resmi harita sağlayıcısı)
 * - Çıktı: assets/logos/<placeId>.<ext>  +  assets/data/.../logo_index.json
 * - İndirilemeyen/bozuk logo indekste null olur; arayüz kategori avatarına düşer.
 *
 * Kullanım: node tools/data_pipeline/download_logos.mjs [--force]
 */

import { readFile, writeFile, mkdir, readdir, stat, rm } from 'node:fs/promises';
import { join, dirname, extname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';

const execFileAsync = promisify(execFile);
const HERE = dirname(fileURLToPath(import.meta.url));
const ROOT = join(HERE, '..', '..');
const DATA_DIR = join(ROOT, 'assets', 'data', 'metropol_istanbul');
const LOGO_DIR = join(ROOT, 'assets', 'logos');
const INDEX_PATH = join(DATA_DIR, 'logo_index.json');
const TMP_DIR = join(HERE, '.logo_tmp');

const FORCE = process.argv.includes('--force');
const MAX_PX = 160;
const CONCURRENCY = 8;
const TIMEOUT_MS = 20000;

const safe = (id) => id.replace(/[^A-Za-z0-9_-]/g, '_');

const extOf = (url, contentType) => {
  const e = extname(new URL(url).pathname).toLowerCase();
  if (['.png', '.jpg', '.jpeg', '.webp', '.gif'].includes(e)) return e;
  if (contentType?.includes('png')) return '.png';
  if (contentType?.includes('webp')) return '.webp';
  if (contentType?.includes('gif')) return '.gif';
  return '.jpg';
};

async function download(url, dest) {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), TIMEOUT_MS);
  try {
    const res = await fetch(url, { signal: ctrl.signal, redirect: 'follow' });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const buf = Buffer.from(await res.arrayBuffer());
    if (buf.length < 512) throw new Error('çok küçük yanıt');
    await writeFile(dest, buf);
    return extOf(url, res.headers.get('content-type'));
  } finally {
    clearTimeout(timer);
  }
}

async function resize(input, output) {
  await execFileAsync('sips', ['-Z', String(MAX_PX), input, '--out', output]);
}

async function main() {
  const places = JSON.parse(await readFile(DATA_DIR + '/places.json', 'utf8'));
  await mkdir(LOGO_DIR, { recursive: true });
  await mkdir(TMP_DIR, { recursive: true });

  const previous = FORCE
    ? {}
    : await readFile(INDEX_PATH, 'utf8')
        .then((t) => JSON.parse(t).entries ?? {})
        .catch(() => ({}));
  if (FORCE) {
    for (const f of await readdir(LOGO_DIR).catch(() => [])) {
      await rm(join(LOGO_DIR, f), { force: true });
    }
  }

  const entries = {};
  const queue = places.filter((p) => p.logoUrl);
  const queueTotal = queue.length;
  let ok = 0, fail = 0, reused = 0;

  const worker = async () => {
    for (;;) {
      const p = queue.shift();
      if (!p) return;
      const id = safe(p.placeId);
      const base = join(LOGO_DIR, id);
      const existing = Object.values(previous).find((v) => v && v.path?.startsWith(`assets/logos/${id}.`));
      if (existing) {
        const file = join(ROOT, existing.path);
        try {
          await stat(file);
          entries[p.placeId] = existing;
          reused++;
          continue;
        } catch {
          /* dosya yok → yeniden indir */
        }
      }
      try {
        const tmp = join(TMP_DIR, id);
        let ext = await download(p.logoUrl, tmp);
        const out = `${base}${ext}`;
        await resize(tmp, out);
        await stat(out);
        const assetPath = `assets/logos/${id}${ext}`;
        entries[p.placeId] = {
          path: assetPath,
          name: p.name,
          logoUrl: p.logoUrl,
        };
        ok++;
      } catch (e) {
        entries[p.placeId] = null;
        fail++;
        if (process.env.VERBOSE) console.warn(`  ✗ ${p.name}: ${e.message}`);
      }
    }
  };

  await Promise.all(Array.from({ length: CONCURRENCY }, worker));

  await writeFile(
    INDEX_PATH,
    JSON.stringify(
      {
        generatedAt: new Date().toISOString(),
        generator: 'tools/data_pipeline/download_logos.mjs',
        source: 'places.json logoUrl (Mallframe resmi)',
        counts: { total: places.length, withLogoUrl: queueTotal, downloaded: ok, reused, failed: fail },
        entries,
      },
      null,
      2,
    ) + '\n',
    'utf8',
  );

  await rm(TMP_DIR, { recursive: true, force: true });

  console.log(`[logos] indirilen: ${ok} · yeniden kullanılan: ${reused} · başarısız: ${fail}`);
  console.log(`[logos] → ${INDEX_PATH}`);
}

main().catch((e) => {
  console.error('[logos] HATA:', e);
  process.exit(1);
});
