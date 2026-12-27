// Draws the picture for the top of the product page and for search results (iOS 27 and later):
//   node ios/listing/header.mjs [language ...]      Out: listing/header/<language>.png
// Apple's "universal asset": 5244 x 2950, PNG, no transparency. Apple crops it differently from place to
// place, so whatever matters stays inside SAFE. The sky is the app's own map; the words are the second
// screenshot's caption. Needs Chrome, playwright-core and, on Linux, the Noto fonts.
import { createRequire } from 'node:module';
import { mkdirSync, readFileSync, readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, '../..');
const { chromium } = createRequire(join(root, 'build/pw/package.json'))('playwright-core');
const W = 5244, H = 2950, SAFE = { x: 1921, y: 660, w: 1402, h: 962 };
const ENGLISH = ['Find what to watch next', 'Picks based on what you’ve rated'];
const fonts = join(root, 'node_modules/@fontsource-variable/space-grotesk/files');
const face = (set, range) => `@font-face { font-family: SG; font-weight: 300 700; unicode-range: ${range};
  src: url(data:font/woff2;base64,${readFileSync(join(fonts, `space-grotesk-${set}-wght-normal.woff2`)).toString('base64')}) }`;
const FACES = [face('latin', 'U+0-FF,U+131,U+152-153,U+2000-206F'), face('latin-ext', 'U+100-130,U+132-151,U+154-19F,U+1E00-1E9F'),
  face('vietnamese', 'U+102-103,U+110-111,U+128-129,U+168-169,U+1A0-1A1,U+1AF-1B0,U+300-301,U+303-304,U+308-309,U+323,U+1EA0-1EF9')].join('');
const map = readFileSync(join(root, 'src/data/map.json'), 'utf8');
const colors = Object.fromEntries([...readFileSync(join(root, 'src/lib/catalog.ts'), 'utf8').split('GENRE_COLORS')[1].split('};')[0].matchAll(/'?([\w-]+)'?: '(#\w{6})'/g)].map((m) => [m[1], m[2]]));
// The icon without its square of sky.
const icon = readFileSync(join(root, 'public/icon.svg'), 'utf8').replace(/<rect width="1024" height="1024" rx.*?\/>/, '').replace('viewBox="0 0 1024 1024"', 'viewBox="90 210 844 640"');

const wanted = process.argv.slice(2);
const languages = ['en-US', ...readdirSync(join(here, 'captions')).map((f) => f.replace('.json', ''))].filter((l) => !wanted.length || wanted.includes(l));
mkdirSync(join(here, 'header'), { recursive: true });
const browser = await chromium.launch({ channel: 'chrome' });
const page = await browser.newPage({ viewport: { width: W, height: H } });
for (const lang of languages) {
  const words = lang === 'en-US' ? ENGLISH : JSON.parse(readFileSync(join(here, 'captions', `${lang}.json`), 'utf8'))['2_picks'];
  await page.setContent(`<html lang="${lang}"><style>${FACES}
    * { margin: 0; box-sizing: border-box }
    body { width: ${W}px; height: ${H}px; overflow: hidden; color: #fff; text-align: center; background: #070817;
      font-family: SG, -apple-system, "Segoe UI", "Yu Gothic UI", "Malgun Gothic", "Leelawadee UI", "Noto Sans", sans-serif }
    :lang(zh-Hans) body { font-family: SG, "Microsoft YaHei UI", "Noto Sans CJK SC", sans-serif }
    :lang(zh-Hant) body { font-family: SG, "Microsoft JhengHei UI", "Noto Sans CJK TC", sans-serif }
    canvas { position: absolute; inset: 0 }
    .in { position: absolute; left: ${SAFE.x}px; width: ${SAFE.w}px; top: ${SAFE.y}px; height: ${SAFE.h}px; display: flex; flex-direction: column; align-items: center; justify-content: center }
    svg { height: 340px; flex: none; margin-bottom: 40px; filter: drop-shadow(0 0 90px #8b7bff88) }
    h1 { font-weight: 700; line-height: 1.1; letter-spacing: -.02em; text-wrap: balance; word-break: auto-phrase }
    :lang(ar) h1 { letter-spacing: 0; line-height: 1.25 } :lang(th) h1 { line-height: 1.3 } :lang(ko) h1 { word-break: keep-all } :lang(zh-Hans) h1, :lang(zh-Hant) h1 { white-space: nowrap }
    p { color: #d3d6fa; font-weight: 500; white-space: nowrap; margin-top: 34px }
  </style><body><canvas width="${W}" height="${H}"></canvas><div class="in">${icon}<h1 dir="auto"></h1><p dir="auto"></p></div></body></html>`);
  const fits = await page.evaluate(async ([[title, sub], map, colors, W, H, SAFE]) => {
    const ctx = document.querySelector('canvas').getContext('2d');
    const mid = [SAFE.x + SAFE.w / 2, SAFE.y + SAFE.h / 2];
    // The whole width of the map, its thick middle behind the words.
    const s = 5300, sx = (v) => mid[0] + (v / 65535 - 0.5) * s, sy = (v) => mid[1] + 120 + (v / 65535 - 0.54) * s;
    ctx.globalCompositeOperation = 'lighter';
    for (const c of map.clusters) for (const [x, y, , n] of c.parts) {
      const r = Math.sqrt(n) * 0.0062 * s, g = ctx.createRadialGradient(sx(x), sy(y), 0, sx(x), sy(y), r);
      g.addColorStop(0, `${colors[c.genre]}3a`); g.addColorStop(1, `${colors[c.genre]}00`);
      ctx.fillStyle = g; ctx.fillRect(sx(x) - r, sy(y) - r, r * 2, r * 2);
    }
    ctx.globalCompositeOperation = 'source-over';
    const bin = atob(map.points), at = (o) => bin.charCodeAt(o) | (bin.charCodeAt(o + 1) << 8);
    for (let i = map.n - 1; i >= 0; i--) {
      const pop = 1 - i / map.n;
      ctx.globalAlpha = 0.62 + 0.38 * pop ** 3;
      ctx.fillStyle = colors[map.clusters[bin.charCodeAt(i * 5 + 4)].genre];
      ctx.beginPath(); ctx.arc(sx(at(i * 5)), sy(at(i * 5 + 2)), 3.6 + 8 * pop ** 6, 0, 7); ctx.fill();
    }
    // The best-known titles shine, spread out so they don't clump.
    const stars = [];
    for (let i = 0; i < 900 && stars.length < 70; i++) {
      const p = [sx(at(i * 5)), sy(at(i * 5 + 2))];
      if (Math.hypot((p[0] - mid[0]) / 1.42, p[1] - mid[1]) > 720 && stars.every((q) => Math.hypot(p[0] - q[0], p[1] - q[1]) > 170)) stars.push(p);
    }
    for (const [x, y] of stars) {
      const g = ctx.createRadialGradient(x, y, 0, x, y, 64);
      g.addColorStop(0, '#3ee6d4bb'); g.addColorStop(1, '#3ee6d400');
      ctx.globalAlpha = 1; ctx.fillStyle = g; ctx.fillRect(x - 64, y - 64, 128, 128);
      ctx.fillStyle = '#eafffb'; ctx.beginPath(); ctx.arc(x, y, 15, 0, 7); ctx.fill();
    }
    // Dark behind the words.
    ctx.save(); ctx.translate(...mid); ctx.scale(1.42, 1);
    const dark = ctx.createRadialGradient(0, 0, 0, 0, 0, 980);
    for (const [t, a] of [[0, 'f7'], [0.5, 'f2'], [0.62, 'd8'], [0.74, '99'], [0.87, '40'], [1, '00']]) dark.addColorStop(t, `#070817${a}`);
    ctx.fillStyle = dark; ctx.fillRect(-980, -980, 1960, 1960); ctx.restore();

    const box = document.querySelector('.in'), h1 = document.querySelector('h1'), p = document.querySelector('p');
    h1.textContent = title; p.textContent = sub;
    h1.style.fontSize = p.style.fontSize = '80px';
    await Promise.all([...document.fonts].map((f) => f.load()));
    const tall = () => [...box.children].reduce((sum, e) => sum + e.getBoundingClientRect().height, 74);
    let size = 196, small = 76;
    // The words' own width: a wrapped heading is as wide as its box.
    const range = document.createRange(); range.selectNodeContents(h1);
    const wide = () => range.getBoundingClientRect().width;
    const lines = () => Math.round(h1.offsetHeight / (size * parseFloat(getComputedStyle(h1).lineHeight) / size));
    for (h1.style.fontSize = `${size}px`; size > 100 && (lines() > 2 || wide() > SAFE.w - 90 || tall() > SAFE.h - 60); ) h1.style.fontSize = `${size -= 2}px`;
    for (p.style.fontSize = `${small}px`; small > 50 && p.offsetWidth > SAFE.w - 90; ) p.style.fontSize = `${small -= 1}px`;
    return lines() <= 2 && wide() <= SAFE.w && p.offsetWidth <= SAFE.w && tall() <= SAFE.h;
  }, [words, JSON.parse(map), colors, W, H, SAFE]);
  if (!fits) throw new Error(`${lang}: the words don't fit`);
  await page.screenshot({ path: join(here, 'header', `${lang}.png`) });
  console.log(lang);
}
await browser.close();
