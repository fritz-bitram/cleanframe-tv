// Development only. Exercises the Android TV adapter against a synthetic bridge.
// The bridge records calls; it does not prove behaviour on a real Google TV.
import { mkdirSync } from 'node:fs';
import { openPreview, root } from './browser.mjs';

const out = root + '.local/qa/android/';
mkdirSync(out, { recursive: true });
let failures = 0, passed = 0;
function check(name, ok, detail) {
  if (ok) { passed++; console.log(name + ': passed'); }
  else { failures++; console.log(name + ': FAILED ' + JSON.stringify(detail === undefined ? null : detail)); }
}

function fakeBridge() {
  const inputs = [
    { id: 'com.tcl.tvinput/.HdmiService/HW2', label: 'HDMI 1', name: 'PlayStation', connected: true, active: false },
    { id: 'com.tcl.tvinput/.HdmiService/HW3', label: 'HDMI 2', name: '', connected: true, active: false },
    { id: 'com.tcl.tvinput/.HdmiService/HW4', label: 'HDMI 3', name: '', connected: false, active: false }
  ];
  const calls = [];
  window.__androidCalls = calls;
  const reply = value => JSON.stringify(value);
  window.CleanFrameAndroid = {
    apps: () => { calls.push(['apps']); return reply([
      { pkg: 'com.netflix.ninja', name: 'Netflix', icon: '' },
      { pkg: 'com.google.android.youtube.tv', name: 'YouTube', icon: '' },
      { pkg: 'com.plexapp.android', name: 'Plex', icon: '' }]); },
    inputs: () => { calls.push(['inputs']); return reply(inputs); },
    launch: pkg => { calls.push(['launch', pkg]); return pkg === 'missing.app' ? reply({ error: 'This app is not installed.' }) : reply({ ok: true }); },
    setInput: id => { calls.push(['setInput', id]); return reply({ ok: true }); },
    rename: raw => {
      const req = JSON.parse(raw); calls.push(['rename', req.input]);
      setTimeout(() => {
        const item = inputs.find(i => i.id === req.input);
        if (item) item.name = 'Apple TV Box';
        window.CleanFrameAndroidReply(req.reply, JSON.stringify({ name: 'Apple TV Box' }));
      }, 20);
      return reply({ ok: true });
    },
    openHome: () => { calls.push(['openHome']); return reply({ ok: true }); },
    openSettings: () => { calls.push(['openSettings']); return reply({ ok: true }); }
  };
}

const preview = await openPreview({ publicFonts: true });
try {
  const page = await preview.browser.newPage({ viewport: { width: 1920, height: 1080 } });
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));
  await page.addInitScript(fakeBridge);
  // A saved Home with three apps and one HDMI input, as on a configured TV.
  await page.addInitScript(() => {
    if (sessionStorage.getItem('seeded')) return;
    sessionStorage.setItem('seeded', '1');
    localStorage.setItem('cleanframe.home.v1', JSON.stringify({ version: 2, look: { bg: 'photo', layout: 'dock', apps: 'both', controls: 'icons', focus: 'glass', material: 'soft', font: 'manrope', wall: 'misty' },
      home: ['netflix', 'youtube', 'com.plexapp.android', 'hdmi.1', 'hdmi.2'], recent: [], lastApp: 'netflix', mode: 'fixed',
      appRecords: [{ id: 'com.plexapp.android', appId: 'com.plexapp.android', name: 'Plex', brand: '', icon: '' },
        { id: 'hdmi.1', appId: 'hdmi.1', name: 'PlayStation', brand: 'hdmi', icon: '' }, { id: 'hdmi.2', appId: 'hdmi.2', name: 'HDMI 2', brand: 'hdmi', icon: '' }] }));
  });
  await page.goto(preview.baseURL + '/home/', { waitUntil: 'load' });
  await page.waitForFunction(() => window.ShoreQA && window.ShoreQA.ready(), null, { timeout: 15000 });
  const state = () => page.evaluate(() => window.ShoreQA.state());
  const calls = () => page.evaluate(() => window.__androidCalls.slice());

  let s = await state();
  check('Saved Home keeps apps and HDMI inputs in order', JSON.stringify(s.home) === JSON.stringify(['netflix', 'youtube', 'com.plexapp.android', 'hdmi.1', 'hdmi.2']), s.home);
  const controls = await page.evaluate(() => window.ShoreQA.actions().filter(a => a.indexOf('util.') === 0));
  check('Art Mode is hidden without a native Art app', JSON.stringify(controls) === JSON.stringify(['util.apps', 'util.settings']), controls);
  const tile = await page.locator('#track .tile').nth(3).textContent();
  check('HDMI tile shows its custom name', /PlayStation/.test(tile), tile);
  check('HDMI tile uses the bundled HDMI mark', await page.locator('#track .tile').nth(3).locator('[data-mark="hdmi"]').count() === 1);
  await page.screenshot({ path: out + 'home-dock.png' });

  await page.keyboard.press('Enter');
  await page.waitForTimeout(50);
  check('Netflix launches through its Android package', (await calls()).some(c => c[0] === 'launch' && c[1] === 'com.netflix.ninja'), await calls());

  await page.evaluate(() => window.ShoreQA.nav('right', 'right', 'right'));
  await page.keyboard.press('Enter');
  await page.waitForTimeout(50);
  check('OK on an HDMI tile switches to that input', (await calls()).some(c => c[0] === 'setInput' && c[1] === 'com.tcl.tvinput/.HdmiService/HW2'), await calls());

  s = await page.evaluate(() => window.ShoreQA.nav('up', 'right', 'ok'));
  check('Settings opens from the second Home control', s.view === 'settings', s.view);
  s = await page.evaluate(() => window.ShoreQA.activate('settings.group.samsung') || null);
  let actions = await page.evaluate(() => window.ShoreQA.actions());
  const platformRow = await page.evaluate(() => document.body.textContent.indexOf('Samsung') < 0);
  check('Platform group carries no Samsung wording', platformRow);
  await page.evaluate(() => window.ShoreQA.activate('samsung.inputs'));
  await page.waitForTimeout(50);
  actions = await page.evaluate(() => window.ShoreQA.actions());
  check('Inputs lists each input and one rename entry', ['input.1', 'input.2', 'input.3', 'inputs.names'].every(a => actions.indexOf(a) >= 0) && !actions.some(a => a.indexOf('rename.') === 0), actions);
  await page.screenshot({ path: out + 'settings-inputs.png' });
  check('Rename inputs opens its own screen', !!(await page.evaluate(() => window.ShoreQA.activate('inputs.names'))));
  actions = await page.evaluate(() => window.ShoreQA.actions());
  check('Input names lists one rename action per input', ['rename.1', 'rename.2', 'rename.3'].every(a => actions.indexOf(a) >= 0), actions);
  await page.screenshot({ path: out + 'settings-names.png' });

  await page.evaluate(() => window.ShoreQA.activate('rename.2'));
  await page.waitForTimeout(150);
  s = await state();
  const record = s.appRecords.find(r => r.id === 'hdmi.2');
  check('Rename saves the new HDMI name for Home', record && record.name === 'Apple TV Box', s.appRecords);
  actions = await page.evaluate(() => document.querySelector('#appearanceRows').textContent);
  check('Input names shows the new name', /Apple TV Box/.test(actions), actions);

  await page.evaluate(() => window.ShoreQA.nav('back', 'back', 'back', 'back'));
  await page.waitForTimeout(50);
  const renamed = await page.locator('#track .tile').nth(4).textContent();
  check('Home tile updates after rename', /Apple TV Box/.test(renamed), renamed);

  await page.evaluate(() => window.ShoreQA.scene('apps'));
  await page.waitForTimeout(100);
  s = await state();
  check('All apps includes installed apps and HDMI inputs', ['hdmi.1', 'hdmi.2', 'hdmi.3', 'netflix', 'youtube', 'com.plexapp.android'].every(id => s.catalog.ids.indexOf(id) >= 0), s.catalog.ids);

  await page.reload({ waitUntil: 'load' });
  await page.waitForFunction(() => window.ShoreQA && window.ShoreQA.ready(), null, { timeout: 15000 });
  s = await state();
  check('Restart keeps the renamed input and HDMI mark', s.appRecords.some(r => r.id === 'hdmi.2' && r.name === 'Apple TV Box' && r.brand === 'hdmi'), s.appRecords);
  await page.screenshot({ path: out + 'home-renamed.png' });

  for (const viewport of [{ width: 1280, height: 720 }]) {
    await page.setViewportSize(viewport);
    await page.waitForTimeout(100);
    await page.screenshot({ path: out + 'home-' + viewport.width + '.png' });
  }
  check('No page errors', errors.length === 0, errors);

  // First start with no saved Home: installed known apps, then connected HDMI inputs only.
  const fresh = await preview.browser.newPage({ viewport: { width: 1920, height: 1080 } });
  const freshErrors = [];
  fresh.on('pageerror', error => freshErrors.push(error.message));
  await fresh.addInitScript(fakeBridge);
  await fresh.goto(preview.baseURL + '/home/', { waitUntil: 'load' });
  await fresh.waitForFunction(() => window.ShoreQA && window.ShoreQA.ready(), null, { timeout: 15000 });
  s = await fresh.evaluate(() => window.ShoreQA.state());
  check('First start shows installed apps and connected HDMI inputs', JSON.stringify(s.home) === JSON.stringify(['netflix', 'youtube', 'hdmi.1', 'hdmi.2']), s.home);
  check('First start saves HDMI names for the next start', s.appRecords.some(r => r.id === 'hdmi.1' && r.name === 'PlayStation' && r.brand === 'hdmi'), s.appRecords);
  await fresh.screenshot({ path: out + 'home-first-start.png' });
  check('First start has no page errors', freshErrors.length === 0, freshErrors);

  // Google TV renders apps at 960x540 CSS pixels (density 2) in WebView's mobile layout, where
  // innerWidth grows to the 1920px stage. The stage must still shrink to fit the screen.
  for (const tv of [{ width: 960, height: 540, scale: 2 }, { width: 1280, height: 720, scale: 1.5 }]) {
    const ctx = await preview.browser.newContext({ viewport: { width: tv.width, height: tv.height }, deviceScaleFactor: tv.scale, isMobile: true });
    const mobile = await ctx.newPage();
    await mobile.addInitScript(fakeBridge);
    await mobile.goto(preview.baseURL + '/home/', { waitUntil: 'load' });
    await mobile.waitForFunction(() => window.ShoreQA && window.ShoreQA.ready(), null, { timeout: 15000 });
    const box = await mobile.evaluate(() => { const r = document.querySelector('.stage').getBoundingClientRect(); return { w: Math.round(r.width), h: Math.round(r.height), x: Math.round(r.left), y: Math.round(r.top) }; });
    check('TV WebView ' + tv.width + 'x' + tv.height + ' shows the whole stage', box.w === tv.width && box.h === tv.height && box.x === 0 && box.y === 0, box);
    const dockVisible = await mobile.evaluate(() => { const r = document.querySelector('#track .tile').getBoundingClientRect(); return r.bottom <= document.documentElement.clientHeight && r.right <= document.documentElement.clientWidth; });
    check('TV WebView ' + tv.width + 'x' + tv.height + ' keeps the dock on screen', dockVisible);
    await mobile.screenshot({ path: out + 'tv-webview-' + tv.width + '.png' });
    await ctx.close();
  }
} finally {
  await preview.close();
}
console.log(passed + ' checks passed; ' + failures + ' failure(s). Screenshots: .local/qa/android/');
process.exit(failures ? 1 : 0);
