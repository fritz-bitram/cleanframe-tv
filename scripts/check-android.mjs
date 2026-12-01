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
  const calls = [], keys = {};
  const names = { 'com.netflix.ninja': 'Netflix', 'com.google.android.youtube.tv': 'YouTube', 'com.plexapp.android': 'Plex' };
  const installed = Object.keys(names).filter(pkg => sessionStorage.getItem('fakeRemoved') !== pkg);
  // Like the TV, the bridge keeps chosen icons across restarts.
  const savedIcons = JSON.parse(sessionStorage.getItem('fakeIcons') || '{}');
  const savedNames = JSON.parse(sessionStorage.getItem('fakeNames') || '{}');
  inputs.forEach(i => { if (savedIcons[i.id]) i.icon = savedIcons[i.id]; if (savedNames[i.id]) i.name = savedNames[i.id]; });
  window.__androidCalls = calls;
  const reply = value => JSON.stringify(value);
  window.CleanFrameAndroid = {
    apps: () => { calls.push(['apps']); return reply(installed.map(pkg => ({ pkg, name: names[pkg], icon: '' }))); },
    appState: pkg => reply({ installed: installed.indexOf(pkg) >= 0, removable: pkg === 'com.plexapp.android' && installed.indexOf(pkg) >= 0 }),
    appInfo: pkg => { calls.push(['appInfo', pkg]); return reply({ ok: true }); },
    uninstall: raw => {
      const req = JSON.parse(raw); calls.push(['uninstall', req.pkg]);
      setTimeout(() => {
        installed.splice(installed.indexOf(req.pkg), 1);
        sessionStorage.setItem('fakeRemoved', req.pkg);
        window.CleanFrameAndroidReply(req.reply, JSON.stringify({ removed: true }));
      }, 20);
      return reply({ ok: true });
    },
    inputs: () => { calls.push(['inputs']); return reply(inputs); },
    launch: pkg => { calls.push(['launch', pkg]); return pkg === 'missing.app' ? reply({ error: 'This app is not installed.' }) : reply({ ok: true }); },
    setInput: id => { calls.push(['setInput', id]); return reply({ ok: true }); },
    rename: raw => {
      const req = JSON.parse(raw); calls.push(['rename', req.input]);
      setTimeout(() => {
        const item = inputs.find(i => i.id === req.input);
        if (item) item.name = 'Apple TV Box';
        savedNames[req.input] = 'Apple TV Box'; sessionStorage.setItem('fakeNames', JSON.stringify(savedNames));
        window.CleanFrameAndroidReply(req.reply, JSON.stringify({ name: 'Apple TV Box' }));
      }, 20);
      return reply({ ok: true });
    },
    openHome: () => { calls.push(['openHome']); return reply({ ok: true }); },
    homeAvailable: () => reply({ available: window.__homeAvailable === true }),
    // A stand-in for an icon the owner copied to the TV (no brand artwork in this repository).
    customIcons: () => {
      const c = document.createElement('canvas'); c.width = 64; c.height = 48;
      const x = c.getContext('2d'); x.fillStyle = '#fff'; x.beginPath(); x.ellipse(32, 24, 30, 22, 0, 0, Math.PI * 2); x.fill();
      return reply([{ id: 'c-playstation', name: 'playstation', url: c.toDataURL('image/png'), metrics: { n: 240, x: 3, y: 30, w: 234, h: 180, fill: 0.78 } },
        { id: 'BAD id', url: 'javascript:alert(1)', metrics: {} }]);
    },
    setIcon: raw => {
      const req = JSON.parse(raw); calls.push(['setIcon', req.input, req.icon]);
      const item = inputs.find(i => i.id === req.input);
      if (item) item.icon = req.icon;
      savedIcons[req.input] = req.icon; sessionStorage.setItem('fakeIcons', JSON.stringify(savedIcons));
      return reply({ ok: true });
    },
    remoteKeys: () => reply(keys),
    remoteHelper: () => reply({ running: window.__helperRunning !== false, allowed: window.__helperAllowed !== false }),
    learnKey: raw => {
      const req = JSON.parse(raw); calls.push(['learnKey', req.target]);
      setTimeout(() => { keys[req.target] = 'KEYCODE_PROG_RED'; window.CleanFrameAndroidReply(req.reply, JSON.stringify({ ok: true })); }, 20);
      return reply({ ok: true });
    },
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
    localStorage.setItem('cleanframe.home.v1', JSON.stringify({ version: 2, look: { bg: 'photo', layout: 'dock', apps: 'both', controls: 'icons', focus: 'glass', material: 'soft', font: 'manrope', wall: 'glacier' },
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
  check('PlayStation input gets the owner\'s PlayStation icon', await page.locator('#track .tile').nth(3).locator('[data-mark="c-playstation"] .mk.is-custom').count() === 1);
  check('Invalid custom icons are ignored', await page.evaluate(() => JSON.stringify(FrameDevice.customIcons().map(c => c.id))) === '["c-playstation"]');
  check('Unnamed input keeps the HDMI icon', await page.locator('#track .tile').nth(4).locator('[data-mark="hdmi"]').count() === 1);
  check('Google TV layout is active', await page.evaluate(() => document.querySelector('.stage').classList.contains('p-android')));
  const dock = await page.evaluate(() => { const r = document.querySelector('#track .tile').getBoundingClientRect(); return Math.round(r.bottom); });
  check('Dock sits lower on Google TV', dock > 930 && dock <= 990, dock);
  const sizes = await page.evaluate(() => ({ clock: document.querySelector('.caption .clock').getBoundingClientRect().height,
    label: parseFloat(getComputedStyle(document.querySelector('#track .tile .label')).fontSize) }));
  check('Clock is larger and tile labels smaller', sizes.clock > 90 && sizes.label <= 30, sizes);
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
  let actions = await page.evaluate(() => window.ShoreQA.actions());
  check('TV settings start with Inputs', actions.filter(a => a.indexOf('settings.group.') === 0)[0] === 'settings.group.inputs', actions);
  check('Platform group carries no Samsung wording', await page.evaluate(() => document.body.textContent.indexOf('Samsung') < 0));
  await page.screenshot({ path: out + 'settings.png' });
  await page.evaluate(() => window.ShoreQA.activate('settings.group.inputs'));
  await page.waitForTimeout(50);
  actions = await page.evaluate(() => window.ShoreQA.actions());
  check('Inputs lists each input with its icon', ['input.1', 'input.2', 'input.3'].every(a => actions.indexOf(a) >= 0) && actions.indexOf('inputs.names') < 0 &&
    await page.locator('#appearanceRows [data-mark="c-playstation"]').count() === 1, actions);
  s = await state();
  check('Inputs focuses the first input, not Back', s.focusAction === 'input.1', s.focusAction);
  await page.screenshot({ path: out + 'settings-inputs.png' });
  s = await page.evaluate(() => window.ShoreQA.activate('input.2'));
  actions = await page.evaluate(() => window.ShoreQA.actions());
  check('OK on an input opens its menu', s && s.view === 'menu' && ['menu.open', 'menu.rename', 'menu.icon.c-playstation', 'menu.icon.console', 'menu.icon.pc', 'menu.remove'].every(a => actions.indexOf(a) >= 0), actions);
  await page.screenshot({ path: out + 'menu-input.png' });
  await page.evaluate(() => window.ShoreQA.activate('menu.rename'));
  await page.waitForTimeout(150);
  s = await state();
  const record = s.appRecords.find(r => r.id === 'hdmi.2');
  check('Rename saves the new HDMI name for Home', record && record.name === 'Apple TV Box', s.appRecords);
  check('Menu shows the new name', /Apple TV Box/.test(await page.evaluate(() => document.querySelector('#sheetView').textContent)));
  await page.evaluate(() => window.ShoreQA.activate('menu.icon.pc'));
  await page.waitForTimeout(50);
  s = await state();
  check('Choosing an icon saves it', (await calls()).some(c => c[0] === 'setIcon' && c[1] === 'com.tcl.tvinput/.HdmiService/HW3' && c[2] === 'pc') &&
    s.appRecords.some(r => r.id === 'hdmi.2' && r.brand === 'pc'), [await calls(), s.appRecords]);
  check('The chosen icon is marked', await page.locator('.menu-icon.is-chosen [data-mark="pc"]').count() === 1);
  check('The owner\'s icon comes first and is named', await page.evaluate(() => { const b = document.querySelector('.menu-icon'); return b.getAttribute('data-action') + '|' + b.textContent; }) === 'menu.icon.c-playstation|PlayStation');
  await page.evaluate(() => window.ShoreQA.activate('menu.icon.c-playstation'));
  await page.waitForTimeout(50);
  s = await state();
  check('The owner\'s icon can be chosen for any input', s.appRecords.some(r => r.id === 'hdmi.2' && r.brand === 'c-playstation'), s.appRecords);
  await page.evaluate(() => window.ShoreQA.activate('menu.icon.pc'));
  await page.waitForTimeout(50);
  s = await page.evaluate(() => window.ShoreQA.nav('back'));
  await page.waitForTimeout(50);
  const inputsText = await page.evaluate(() => document.querySelector('#appearanceRows').textContent);
  check('Back returns to Inputs with the new name and icon', s.view === 'appearance' && /Apple TV Box/.test(inputsText) &&
    await page.locator('#appearanceRows [data-mark="pc"]').count() === 1, [s.view, inputsText]);

  await page.evaluate(() => window.ShoreQA.nav('back'));
  await page.evaluate(() => window.ShoreQA.activate('settings.group.samsung'));
  actions = await page.evaluate(() => window.ShoreQA.actions());
  check('TV group offers remote buttons and hides a missing Google TV Home', actions.indexOf('samsung.remote') >= 0 && actions.indexOf('samsung.home') < 0, actions);
  await page.evaluate(() => window.ShoreQA.activate('samsung.remote'));
  actions = await page.evaluate(() => window.ShoreQA.actions());
  check('Remote buttons lists Netflix, Prime Video, YouTube and Settings', ['learn.netflix', 'learn.primevideo', 'learn.youtube', 'learn.settings'].every(a => actions.indexOf(a) >= 0), actions);
  await page.evaluate(() => window.ShoreQA.activate('learn.netflix'));
  await page.waitForTimeout(100);
  const remoteText = await page.evaluate(() => document.querySelector('#appearanceRows').textContent);
  check('Learning a button records it', (await calls()).some(c => c[0] === 'learnKey' && c[1] === 'netflix') && /PROG_RED|Prog red|assigned/i.test(remoteText), remoteText);
  await page.screenshot({ path: out + 'settings-remote.png' });
  const helperOff = await page.evaluate(() => { window.__helperRunning = false; window.__helperAllowed = false; window.ShoreQA.nav('down'); window.ShoreQA.nav('up');
    const text = document.querySelector('#appearanceRows').textContent; window.__helperRunning = true; window.__helperAllowed = true; return text; });
  check('Remote buttons says when the helper is off and how to fix it', /Remote helper is off.*TV-einrichten\.bat/.test(helperOff), helperOff);
  await page.evaluate(() => window.ShoreQA.nav('back', 'back', 'back'));
  await page.waitForTimeout(50);
  s = await state();
  check('Back returns to Home', s.view === 'home', s.view);
  s = await page.evaluate(() => window.ShoreQA.nav('back'));
  check('Back on Home stays on Home when Google TV Home is off', s.view === 'home' && await page.evaluate(() => document.querySelector('#sheet').hidden), s.view);
  s = await page.evaluate(() => { window.CleanFrameRemote.openSettings(); return window.ShoreQA.state(); });
  check('Remote Settings button opens CleanFrame settings', s.view === 'settings', s.view);
  await page.evaluate(() => window.ShoreQA.activate('settings.group.background'));
  await page.evaluate(() => window.ShoreQA.activate('background.wallpaper'));
  await page.waitForTimeout(100);
  const walls = await page.evaluate(() => [document.querySelectorAll('.wallpaper-rows > *').length, (document.querySelector('.wallpaper-count') || {}).textContent]);
  check('Wallpaper picker offers only the seven chosen photos', /of 7/.test(walls[1] || ''), walls);
  await page.screenshot({ path: out + 'wallpapers.png' });

  await page.evaluate(() => window.ShoreQA.nav('back', 'back', 'back', 'back'));
  await page.waitForTimeout(50);
  const renamed = await page.locator('#track .tile').nth(4).textContent();
  check('Home tile updates after rename', /Apple TV Box/.test(renamed), renamed);

  await page.evaluate(() => window.ShoreQA.scene('apps'));
  await page.waitForTimeout(100);
  s = await state();
  check('All apps includes installed apps and HDMI inputs', ['hdmi.1', 'hdmi.2', 'hdmi.3', 'netflix', 'youtube', 'com.plexapp.android'].every(id => s.catalog.ids.indexOf(id) >= 0), s.catalog.ids);

  // Hold OK on an app: its menu.
  s = await page.evaluate(() => { window.ShoreQA.scene('home'); window.ShoreQA.nav('down', 'left', 'left', 'left', 'left', 'left', 'right', 'right'); return window.ShoreQA.state(); });
  check('Plex is focused on Home', s.selected === 'com.plexapp.android', s.selected);
  s = await page.evaluate(() => { window.CleanFrameRemote.longPress(); return window.ShoreQA.state(); });
  actions = await page.evaluate(() => window.ShoreQA.actions());
  check('Holding OK on an app opens its menu', s.view === 'menu' && ['menu.open', 'menu.earlier', 'menu.later', 'menu.remove', 'menu.info', 'menu.uninstall'].every(a => actions.indexOf(a) >= 0), [s.view, actions]);
  await page.screenshot({ path: out + 'menu-app.png' });
  s = await page.evaluate(() => window.ShoreQA.activate('menu.later'));
  check('Move right moves the app one place and keeps the menu open', s.view === 'menu' && s.home.indexOf('com.plexapp.android') === 3, s.home);
  await page.evaluate(() => window.ShoreQA.activate('menu.info'));
  check('App info opens Android\'s app page', (await calls()).some(c => c[0] === 'appInfo' && c[1] === 'com.plexapp.android'));
  await page.evaluate(() => window.ShoreQA.activate('menu.uninstall'));
  await page.waitForTimeout(150);
  s = await state();
  check('Uninstall removes the app from Home and All apps', (await calls()).some(c => c[0] === 'uninstall' && c[1] === 'com.plexapp.android') && s.view === 'home' &&
    s.home.indexOf('com.plexapp.android') < 0 && s.catalog.ids.indexOf('com.plexapp.android') < 0, [s.view, s.home, s.catalog.ids]);
  check('Uninstall is saved', await page.evaluate(() => JSON.parse(localStorage.getItem('cleanframe.home.v1')).home.indexOf('com.plexapp.android') < 0));
  s = await page.evaluate(() => { window.ShoreQA.nav('left', 'left', 'left', 'left', 'left'); window.CleanFrameRemote.longPress(); return window.ShoreQA.state(); });
  actions = await page.evaluate(() => window.ShoreQA.actions());
  check('A pre-installed app offers App info but no Uninstall, and no move past the edge', s.view === 'menu' && actions.indexOf('menu.info') >= 0 &&
    actions.indexOf('menu.uninstall') < 0 && actions.indexOf('menu.earlier') < 0, actions);
  s = await page.evaluate(() => window.ShoreQA.nav('back'));
  check('Back closes the menu', s.view === 'home', s.view);
  s = await page.evaluate(() => { window.ShoreQA.nav('up'); window.CleanFrameRemote.longPress(); return window.ShoreQA.state(); });
  check('Holding OK on a Home control is a normal OK', s.view === 'settings' || s.view === 'apps', s.view);
  await page.evaluate(() => window.ShoreQA.scene('apps'));
  s = await page.evaluate(() => { window.ShoreQA.nav('down'); window.CleanFrameRemote.longPress(); return window.ShoreQA.state(); });
  check('Holding OK in All apps opens the app menu', s.view === 'menu', s.view);
  await page.evaluate(() => window.ShoreQA.scene('home'));
  check('No page errors after the menus', errors.length === 0, errors);

  await page.reload({ waitUntil: 'load' });
  await page.waitForFunction(() => window.ShoreQA && window.ShoreQA.ready(), null, { timeout: 15000 });
  s = await state();
  check('Restart keeps the renamed input and HDMI mark', s.appRecords.some(r => r.id === 'hdmi.2' && r.name === 'Apple TV Box' && r.brand === 'pc'), s.appRecords);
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
  check('First start saves HDMI names for the next start', s.appRecords.some(r => r.id === 'hdmi.1' && r.name === 'PlayStation' && r.brand === 'c-playstation'), s.appRecords);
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
