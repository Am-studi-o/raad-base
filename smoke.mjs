// Smoke test for the published raad-base build. Runs after deploy, in CI.
// Reports console/page errors, how much of the frame is near-black, and whether a drag on the
// movement stick changes the frame. The dark-pixel ratio is reported, not enforced: this build is
// new and its first numbers are what we want to see, not what we want to fail on.
import { chromium } from 'playwright';

const URL = process.env.SMOKE_URL || 'https://am-studi-o.github.io/raad-base/';
// The build opens on the title screen, where a stick drag is supposed to do nothing. The test is
// about the level, so it asks for the level: ?skip_title=1 is honoured by ui/title.gd.
const LEVEL_URL = URL + (URL.includes('?') ? '&' : '?') + 'skip_title=1';
const DARK_LIMIT = Number(process.env.SMOKE_DARK_LIMIT || '0.90');
const errors = [];
// Godot prints its WARNINGs through console.error in the web build, so counting every console.error
// as a failure made four "Bone index -1" warnings from the placeholder enemy rig read as errors.
// Warnings are collected and reported; only ERROR lines fail the run.
const warnings = [];
const camLines = [];
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
page.on('console', m => {
  if (m.type() === 'error') {
    const t = m.text();
    if (t.includes('WARNING:') || t.trimStart().startsWith('at:')) warnings.push(t);
    else errors.push('console: ' + t);
  }
  if (m.text().includes('[CAM]')) camLines.push(m.text());
});
page.on('pageerror', e => errors.push('pageerror: ' + (e && e.message ? e.message : String(e))));

const shot = async (path) => {
  try {
    return await page.screenshot(path ? { path, timeout: 180000, animations: 'disabled' } : { timeout: 180000, animations: 'disabled' });
  } catch (e) {
    errors.push('screenshot ' + (path || 'buffer') + ': ' + e.message.split('\n')[0]);
    return null;
  }
};

// Console and pageerror miss a rejected promise, which is how the browser reports a refused
// pointer lock ("NotAllowedError: A user gesture is required..."). Collect those too.
await page.addInitScript(() => {
  window.__raadRejections = [];
  window.addEventListener('unhandledrejection', e => {
    const r = e && e.reason;
    window.__raadRejections.push(r && r.message ? r.message : String(r));
  });
});

await page.goto(LEVEL_URL, { waitUntil: 'domcontentloaded', timeout: 60000 });
await page.waitForFunction(() => {
  const s = document.querySelector('#status');
  return !s || getComputedStyle(s).display === 'none' || s.innerText.trim() === '';
}, null, { timeout: 180000 }).catch(() => errors.push('load: the splash never cleared within 180s'));

// The splash can clear before the first real frame is drawn, and this build is heavy enough that
// the gap is seconds. Poll until the frame is not black rather than trusting a fixed wait.
const darkRatio = async () => page.evaluate(async () => {
  const c = document.querySelector('canvas');
  if (!c) return 1;
  const g = document.createElement('canvas');
  g.width = 320; g.height = 180;
  const ctx = g.getContext('2d');
  ctx.drawImage(c, 0, 0, g.width, g.height);
  const d = ctx.getImageData(0, 0, g.width, g.height).data;
  let n = 0, dark = 0;
  for (let i = 0; i < d.length; i += 4) { n++; if (d[i] < 20 && d[i+1] < 20 && d[i+2] < 20) dark++; }
  return dark / n;
});
let waited = 0;
while (waited < 40000) {
  const r = await darkRatio().catch(() => 1);
  if (r < DARK_LIMIT) break;
  await page.waitForTimeout(2000);
  waited += 2000;
}
await shot('smoke.png');

const dark = await page.evaluate(async () => {
  const c = document.querySelector('canvas');
  if (!c) return 1;
  const g = document.createElement('canvas');
  g.width = 320; g.height = 180;
  const ctx = g.getContext('2d');
  ctx.drawImage(c, 0, 0, g.width, g.height);
  const d = ctx.getImageData(0, 0, g.width, g.height).data;
  let n = 0, dark = 0;
  for (let i = 0; i < d.length; i += 4) { n++; if (d[i] < 20 && d[i+1] < 20 && d[i+2] < 20) dark++; }
  return dark / n;
});

// Frame time over two seconds. This is headless server Chrome, so it is a regression signal for
// this build, not a prediction of what a phone GPU does.
const frameMs = await page.evaluate(async () => {
  return await new Promise(resolve => {
    let n = 0;
    const t0 = performance.now();
    const tick = () => {
      n++;
      const dt = performance.now() - t0;
      if (dt < 2000) requestAnimationFrame(tick); else resolve(dt / n);
    };
    requestAnimationFrame(tick);
  });
}).catch(() => -1);

await page.setViewportSize({ width: 390, height: 844 });
await page.waitForTimeout(1500);
const b2 = await shot('before-mobile.png');
const sx = Math.round(390 * 0.15), sy = Math.round(844 * 0.85);
await page.mouse.move(sx, sy);
await page.mouse.down();
for (let i = 1; i <= 12; i++) await page.mouse.move(sx + i * 4, sy - i * 3);
await page.waitForTimeout(1500);
const a2 = await shot('after-mobile.png');
await page.mouse.up();
const moved = !!(b2 && a2) && Buffer.compare(b2, a2) !== 0;

const rejections = await page.evaluate(() => window.__raadRejections || []).catch(() => []);

const lines = [
  `sha: ${(process.env.GITHUB_SHA || '').slice(0, 7)}`,
  `url: ${LEVEL_URL}`,
  `console/page errors: ${errors.length}`,
  `godot warnings: ${warnings.length} (reported, not enforced)`,
  `browser rejections: ${rejections.length} (reported, not enforced)`,
  `dark pixels: ${(dark * 100).toFixed(1)}% (limit ${(DARK_LIMIT * 100).toFixed(0)}%, reported)`,
  `frame ms: ${frameMs > 0 ? frameMs.toFixed(2) : 'n/a'} (headless server Chrome, not a phone)`,
  `stick drag changed the frame: ${moved}`,
  ...camLines.slice(-4)
];
for (const e of errors.slice(0, 40)) lines.push('  ' + e);
for (const w of warnings.slice(0, 6)) lines.push('  warning: ' + w);
for (const e of rejections.slice(0, 10)) lines.push('  rejection: ' + e);
const summary = lines.join('\n');
console.log(summary);
try {
  const fs = await import('node:fs');
  if (process.env.GITHUB_STEP_SUMMARY) fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY, '### smoke\n```\n' + summary + '\n```\n');
} catch {}
await browser.close();

if (errors.length > 0) { console.log('SMOKE FAILED: errors'); process.exit(1); }
if (dark > DARK_LIMIT) { console.log('SMOKE FAILED: the screen is black'); process.exit(1); }
if (!moved) { console.log('SMOKE FAILED: the stick moved nothing'); process.exit(1); }
console.log('SMOKE OK');
