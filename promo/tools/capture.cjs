// Захват экранов «Дорогого сна» из веб-превью (Flutter web, ?preview=…) в 3x.
const { chromium } = require('playwright');
(async () => {
const OUT = require('path').join(__dirname, '..', 'public', 'tex');
// Перед запуском: в корне репозитория flutter build web --no-web-resources-cdn и статический сервер на :8765 из build/web.
const shots = [
  ['ring', 844], ['scan', 844], ['steps', 844], ['paid', 844], ['woke', 844],
  ['home', 844], ['settings', 1250], ['summary', 1900], ['balance', 844],
];
const browser = await chromium.launch();
for (const [scene, h] of shots) {
  const page = await browser.newPage({ viewport: { width: 390, height: h }, deviceScaleFactor: 3 });
  await page.goto(`http://localhost:8765/?preview=${scene}`, { waitUntil: 'networkidle' });
  await page.waitForTimeout(4200);
  await page.screenshot({ path: `${OUT}/${scene}.png` });
  await page.close();
  console.log('ok', scene);
}
await browser.close();
})();
