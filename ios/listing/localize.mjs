// Puts the captions of the other languages (listing/captions/<language>.json) on the English pictures that
// frame.mjs made:  node ios/listing/localize.mjs [language ...]
// Out: listing/screenshots/<language>/ (not committed: app-store.yml draws them before it uploads).
// Needs Chrome, playwright-core and, on Linux, the Noto fonts.
import { createRequire } from 'node:module';
import { mkdirSync, readFileSync, readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, '../..');
const { chromium } = createRequire(join(root, 'build/pw/package.json'))('playwright-core');
const fonts = join(root, 'node_modules/@fontsource-variable/space-grotesk/files');
const face = (set, range) => `@font-face { font-family: SG; font-weight: 300 700; unicode-range: ${range};
  src: url(data:font/woff2;base64,${readFileSync(join(fonts, `space-grotesk-${set}-wght-normal.woff2`)).toString('base64')}) }`;
const FACES = [face('latin', 'U+0-FF,U+131,U+152-153,U+2000-206F'), face('latin-ext', 'U+100-130,U+132-151,U+154-19F,U+1E00-1E9F'),
  face('vietnamese', 'U+102-103,U+110-111,U+128-129,U+168-169,U+1A0-1A1,U+1AF-1B0,U+300-301,U+303-304,U+308-309,U+323,U+1EA0-1EF9')].join('');
// The English caption sits above this line; the phone and its shadow start below it.
const COVER = 352;

const wanted = process.argv.slice(2);
const languages = readdirSync(join(here, 'captions')).map((f) => f.replace('.json', '')).filter((l) => !wanted.length || wanted.includes(l));
const browser = await chromium.launch({ channel: 'chrome' });
const page = await browser.newPage({ viewport: { width: 1320, height: 2868 } });
for (const lang of languages) {
  const captions = JSON.parse(readFileSync(join(here, 'captions', `${lang}.json`), 'utf8'));
  mkdirSync(join(here, 'screenshots', lang), { recursive: true });
  for (const [i, [name, [title, sub]]] of Object.entries(captions).entries()) {
    const picture = readFileSync(join(here, `screenshots/en-US/${name}.png`)).toString('base64');
    // The same background as in frame.mjs, painted over the top of the English picture.
    await page.setContent(`<html lang="${lang}"><style>${FACES}
      * { margin: 0; box-sizing: border-box }
      body { width: 1320px; height: 2868px; overflow: hidden; text-align: center; color: #fff;
        font-family: SG, -apple-system, "Segoe UI", "Yu Gothic UI", "Malgun Gothic", "Leelawadee UI", "Noto Sans", sans-serif }
      :lang(zh-Hans) body { font-family: SG, "Microsoft YaHei UI", "Noto Sans CJK SC", sans-serif }
      :lang(zh-Hant) body { font-family: SG, "Microsoft JhengHei UI", "Noto Sans CJK TC", sans-serif }
      img, .cover { position: absolute; inset: 0; width: 1320px; height: 2868px }
      .cover { clip-path: inset(0 0 ${2868 - COVER}px 0);
        background: radial-gradient(900px 700px at ${i % 2 ? 85 : 15}% 8%, #5a45d655, transparent), radial-gradient(900px 900px at ${i % 2 ? 10 : 90}% 60%, #3ee6d433, transparent), #0b0d1f }
      .text { position: absolute; inset: 70px 60px auto; height: 280px; display: flex; flex-direction: column; justify-content: center; gap: 22px }
      h1 { font-weight: 700; line-height: 1.12; text-wrap: balance; word-break: auto-phrase }
      :lang(ko) h1 { word-break: keep-all }
      p { color: #c4c8f0; white-space: nowrap }
    </style><body><img src="data:image/png;base64,${picture}"><div class="cover"></div>
    <div class="text"><h1 dir="auto"></h1><p dir="auto"></p></div></body></html>`);
    const fits = await page.evaluate(async ([title, sub]) => {
      const h1 = document.querySelector('h1'), p = document.querySelector('p');
      h1.textContent = title; p.textContent = sub;
      await document.querySelector('img').decode();
      await document.fonts.ready;
      // One line if it can be reasonably big, else two.
      const oneLine = () => h1.offsetHeight < parseFloat(h1.style.fontSize) * 1.5 && h1.scrollWidth <= h1.clientWidth;
      let size = 100;
      for (h1.style.fontSize = '100px'; size > 80 && !oneLine(); ) h1.style.fontSize = `${size -= 2}px`;
      if (!oneLine()) for (h1.style.fontSize = `${size = 84}px`; size > 60 && (h1.offsetHeight > size * 2.5 || h1.scrollWidth > h1.clientWidth); ) h1.style.fontSize = `${size -= 2}px`;
      let small = 50;
      for (p.style.fontSize = '50px'; small > 34 && p.scrollWidth > p.clientWidth; ) p.style.fontSize = `${small -= 1}px`;
      return h1.offsetHeight <= size * 2.5 && p.scrollWidth <= p.clientWidth && h1.offsetHeight + p.offsetHeight + 22 <= 285;
    }, [title, sub]);
    if (!fits) throw new Error(`${lang}/${name}: the caption is too long`);
    await page.screenshot({ path: join(here, 'screenshots', lang, `${name}.jpg`), type: 'jpeg', quality: 92 });
  }
  console.log(lang);
}
await browser.close();
