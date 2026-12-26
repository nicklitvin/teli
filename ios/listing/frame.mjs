// Puts captions on the raw screenshots: node ios/listing/frame.mjs RAW_DIR
// RAW_DIR is the "screenshots" artifact of the Screenshots workflow. Needs Playwright.
import { createRequire } from 'node:module';
import { existsSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const { chromium } = createRequire(import.meta.url)('playwright');
const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, '../..');
const raw = process.argv[2];
const SHOTS = [
  ['galaxy', 'Your taste, mapped', '30,000 movies and shows in one galaxy'],
  ['picks', 'Find what to watch next', 'Picks based on what you’ve rated'],
  ['rate', 'Rate it in seconds', 'Good, ok, bad or didn’t finish'],
  ['watched', 'Remember every watch', 'With a note on what stuck with you'],
  ['filters', 'Set the mood', 'Mix genres, decades, themes and creators'],
  ['stats', 'See your habits', 'Top genres, verdicts and your last 30 days'],
];
const b64 = (f) => readFileSync(f).toString('base64');
const font = b64(join(root, 'node_modules/@fontsource-variable/space-grotesk/files/space-grotesk-latin-wght-normal.woff2'));

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1320, height: 2868 } });
for (const [i, [name, title, sub]] of SHOTS.entries()) {
  const file = join(raw, `${name}.png`);
  if (!existsSync(file)) throw new Error(`Missing ${file}`);
  await page.setContent(`<style>
    @font-face { font-family: SG; src: url(data:font/woff2;base64,${font}); font-weight: 300 700 }
    * { margin: 0; box-sizing: border-box }
    body { width: 1320px; height: 2868px; overflow: hidden; text-align: center; color: #fff; font-family: SG;
      background: radial-gradient(900px 700px at ${i % 2 ? 85 : 15}% 8%, #5a45d655, transparent), radial-gradient(900px 900px at ${i % 2 ? 10 : 90}% 60%, #3ee6d433, transparent), #0b0d1f }
    h1 { font-size: 104px; line-height: 1.05; font-weight: 700; letter-spacing: -3px; padding-top: 150px }
    p { font-size: 50px; color: #c4c8f0; margin: 26px 0 84px }
    img { width: 1090px; border-radius: 120px; border: 12px solid #2a2d52; box-shadow: 0 40px 120px #000a }
  </style><h1>${title}</h1><p>${sub}</p><img src="data:image/png;base64,${b64(file)}">`);
  await page.evaluate(() => document.fonts.ready);
  await page.screenshot({ path: join(here, `screenshots/en-US/${i + 1}_${name}.png`) });
}
await browser.close();
