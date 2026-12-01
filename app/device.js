/* Public Tizen application APIs. No Mac server, network address or credentials. */
(function () {
  'use strict';
  var IDS = {
    stremio: 'IkWsFHtOY9.Stremio', netflix: 'org.tizen.netflix-app',
    disneyplus: 'MCmYXNxgcu.DisneyPlus', youtube: '9Ur5IzDKqV.TizenYouTube',
    appletv: 'com.samsung.tv.aria-video', primevideo: 'org.tizen.primevideo',
    abciview: 'mWK87Xghap.ABCiview', sbs: 'OyE7OuxlUi.SBSOnDemand',
    applemusic: 'org.tizen.apple.apple-music'
  };
  var STREAMING = ['as6cYRgkPy.Binge', '73iTZRTc34.Stan', '5b8c3eb16b.BeamCTVDev',
    'cj37Ni3qXM.HBONow', 'LBUAQX1exg.Hulu', 'gzcc4LRFBF.Peacock', 'rJyOSqC6Up.CBSAllAccess',
    'Rk72oKFsRS.OtterKidsProd', '70fRFUwYlD.OtterGAProd', 'PvWgqxV3Xa.YouTubeTV',
    'XtU8fQk2gN.ESPN', 'ZmmGjO6VKO.slingtv', 'VtuWAiZdHN.STARZPlay', 'ckfgqqzvt0.dplus',
    'kk8MbItQ0H.VUDU', 'Jz7aUrV2Q4.Twitch', 'OK2Rdkjmsi.IMDbTV', 'Ob3XhAVMu6.amcplus',
    'KaLitts8bq.tenplaySamsungTizen', 'eYuOiOLYQX.KayoSports', 'Ne2ZsPWdKl.9NOW',
    '3KA0pm7a7V.TubiTV', 'rJeHak5zRg.Spotify', 'icp4AvUPiA.7plus'];
  var CONSUMER_SYSTEM = ['org.tizen.browser', 'com.microsoft.copilot'];
  var EXTRA_BRANDS = {'rJeHak5zRg.Spotify': 'spotify', '5b8c3eb16b.BeamCTVDev': 'hbomax', 'cj37Ni3qXM.HBONow': 'hbomax', '3KA0pm7a7V.TubiTV': 'tubi'};
  var INTERNAL = ['adplatform.ADPlayer', 'WykOS4t4F0.cmsWebApp', '25emanual3.emanual',
    'd0m1lV1nt2.emanual', '2022ePop01.SmartTV',
    'ZODRT12q2l.WebAccountExtension', 'ByJlgt0XeD.CastSettingsApp', 'tv6pbVMQFF.PrivacyChoices'];
  var SELF = 'nClrkHome1.FrameHome';
  function api() { return window.tizen && window.tizen.application; }
  function selfId() {
    try { return api().getCurrentApplication().appInfo.id || SELF; }
    catch (err) { return SELF; }
  }
  function unavailable(done) {
    done({ message: 'Open CleanFrame on the TV to use this control.', detail: 'The web preview cannot control the TV.' });
  }
  function failure(err) {
    return { message: 'The TV could not open this screen.', detail: err && (err.message || err.name) || 'Try again, or press the remote’s Home button to return to CleanFrame.' };
  }
  function bounded(done, timeout) {
    var finished = false, timer = setTimeout(function () { finish({ message: 'The TV did not respond. Please try again.' }); }, timeout || 8000);
    function finish(err, value) { if (finished) return; finished = true; clearTimeout(timer); done(err, value); }
    return finish;
  }
  var sourceCancel = null;
  function cancelSource() { if (sourceCancel) sourceCancel(); }
  function sources(done) {
    var sys = window.tizen && window.tizen.systeminfo, tvw = window.tizen && window.tizen.tvwindow;
    if (!sys || typeof sys.getPropertyValue !== 'function' || !tvw || typeof tvw.setSource !== 'function') { unavailable(done); return; }
    var finish = bounded(done);
    try {
      sys.getPropertyValue('VIDEOSOURCE', function (video) {
        var list = [], byPort = {}, active = null;
        try { if (typeof tvw.getSource === 'function') active = tvw.getSource(); } catch (err) { /* Status may be unavailable while discovery still works. */ }
        function record(src, connected) {
          if (!src || src.type !== 'HDMI' || typeof src.number !== 'number' || !isFinite(src.number) || src.number < 0 || Math.floor(src.number) !== src.number) return;
          var key = String(src.number), item = byPort[key];
          if (!item) {
            item = { number: src.number, name: 'HDMI ' + src.number, connected: false, active: !!(active && active.type === 'HDMI' && active.number === src.number), source: src };
            byPort[key] = item; list.push(item);
          }
          if (connected) { item.connected = true; item.source = src; }
        }
        if (video && Array.isArray(video.disconnected)) video.disconnected.forEach(function (src) { record(src, false); });
        if (video && Array.isArray(video.connected)) video.connected.forEach(function (src) { record(src, true); });
        list.sort(function (a, b) { return a.number - b.number; });
        finish(null, list);
      }, function (err) { finish(failure(err)); });
    } catch (err) { finish(failure(err)); }
  }
  function setSource(port, done) {
    cancelSource();
    var tvw = window.tizen && window.tizen.tvwindow, app = api(), finished = false;
    if (typeof port !== 'number' || !isFinite(port) || port < 0 || Math.floor(port) !== port) { done({ message: 'This HDMI input is not available.' }); return; }
    if (!tvw || typeof tvw.setSource !== 'function' || !app || typeof app.launch !== 'function') { unavailable(done); return; }
    var timer = setTimeout(function () { finish({ message: 'The TV did not respond. Please try again.' }); }, 8000);
    function finish(err, value) {
      if (finished) return;
      finished = true; clearTimeout(timer);
      if (sourceCancel === cancel) sourceCancel = null;
      done(err, value);
    }
    function cancel() { finish({ message: 'Input change cancelled.', cancelled: true }); }
    sourceCancel = cancel;
    sources(function (err, list) {
      if (finished) return;
      if (err) { finish(err); return; }
      var input = null;
      list.some(function (item) { if (item.number === port) { input = item; return true; } return false; });
      if (!input) { finish({ message: 'This HDMI input is no longer available.' }); return; }
      try {
        tvw.setSource(input.source, function (selected) {
          if (finished) return;
          if (selected && (selected.type !== 'HDMI' || selected.number !== port)) { finish({ message: 'The TV selected a different input. Please try again.' }); return; }
          try {
            app.launch('org.tizen.tv-viewer', function () { finish(null, input); }, function () {
              finish({ message: 'The input was selected, but the TV viewer could not open.', detail: 'Use the remote’s Source control to view the input.' });
            });
          } catch (error) { finish({ message: 'The input was selected, but the TV viewer could not open.' }); }
        }, function (error) { if (!finished) finish(failure(error)); });
      } catch (error) { finish(failure(error)); }
    });
  }
  function launchApp(id, done) {
    if (!api()) { unavailable(done); return; }
    var finish = bounded(done);
    try { api().launch(id, function () { finish(null); }, function (err) { finish(failure(err)); }); }
    catch (err) { finish(failure(err)); }
  }
  function launch(brand, done) {
    if (!IDS[brand]) { done({message: 'This app has no launch target.'}); return; }
    launchApp(IDS[brand], done);
  }
  function art(done) {
    if (!api()) { unavailable(done); return; }
    var finish = bounded(done);
    try {
      var data = [new tizen.ApplicationControlData('mode', ['fullscreen']), new tizen.ApplicationControlData('requester', ['mobile'])];
      var control = new tizen.ApplicationControl('http://tizen.org/appcontrol/operation/default', null, null, null, data);
      api().launchAppControl(control, 'org.tizen.art-app', function () { finish(null); }, function (err) { finish(failure(err)); });
    } catch (err) { finish(failure(err)); }
  }
  function home(done) { launchApp('com.samsung.tv.csfs', done); }
  function settings(done) { launchApp('com.samsung.tv.coba.setting', done); }
  function apps(done) {
    if (!api()) { unavailable(done); return; }
    // Large installed catalogues can take longer than a launch response.
    var finish = bounded(done, 20000);
    try {
      api().getAppsInfo(function (list) {
        var known = {}, seen = {}, result = [], self = selfId();
        Object.keys(IDS).forEach(function (brand) { known[IDS[brand]] = brand; });
        list.forEach(function (a) {
          var primary = !!known[a.id], stream = STREAMING.indexOf(a.id) >= 0;
          var consumer = /^[A-Za-z0-9]{10}\.[A-Za-z0-9_-]+$/.test(a.id) || CONSUMER_SYSTEM.indexOf(a.id) >= 0;
          if (a.id === self || INTERNAL.indexOf(a.id) >= 0 || seen[a.id] || !a.name || (!primary && !stream && (!a.show || !consumer))) return;
          if (!primary && /(?:service|worker|preview|promotion|plugin|launcher|test|sdk|^ep[ -]|factory|daemon)/i.test(a.name + ' ' + a.id)) return;
          if (/-dummy$/.test(a.id) || a.id === 'com.samsung.tv.cobalt-yt') return;
          seen[a.id] = true;
          result.push({ appId: a.id, name: a.name, brand: known[a.id] || EXTRA_BRANDS[a.id] || '', icon: a.iconPath || '', rank: primary ? Object.keys(IDS).indexOf(known[a.id]) : (stream ? 20 : 30) });
        });
        result.sort(function (a, b) { return a.rank - b.rank || a.name.toLowerCase().localeCompare(b.name.toLowerCase()); });
        finish(null, result);
      }, function (err) { finish(failure(err)); });
    } catch (err) { finish(failure(err)); }
  }
  var tizenDevice = { launch: launch, launchApp: launchApp, art: art, home: home, settings: settings, apps: apps, sources: sources, setSource: setSource, cancelSource: cancelSource,
    platform: { id: 'tizen', name: 'Samsung', home: 'Samsung Home', homeLine: 'Open Samsung’s Home screen', summary: 'Home and TV settings' } };

  /* Android TV / Google TV: the native launcher shell exposes window.CleanFrameAndroid.
     Every bridge call returns JSON text; rename answers later through CleanFrameAndroidReply. */
  function androidDevice(bridge) {
    var PACKAGES = {
      netflix: 'com.netflix.ninja', youtube: 'com.google.android.youtube.tv', disneyplus: 'com.disney.disneyplus',
      primevideo: 'com.amazon.amazonvideo.livingroom', appletv: 'com.apple.atve.androidtv.appletv',
      stremio: 'com.stremio.one', applemusic: 'com.apple.android.music', spotify: 'com.spotify.tv.android', tubi: 'com.tubitv'
    };
    var byPackage = {}, byTizen = {}, replies = {}, replyN = 0;
    Object.keys(PACKAGES).forEach(function (brand) { byPackage[PACKAGES[brand]] = brand; });
    Object.keys(IDS).forEach(function (brand) { byTizen[IDS[brand]] = brand; });
    function call(name, arg) {
      var raw, data;
      try {
        raw = arg === undefined ? bridge[name]() : bridge[name](arg);
        data = JSON.parse(raw);
      } catch (err) { return { error: { message: 'The TV did not answer.', detail: err && err.message || '' } }; }
      if (data && data.error) return { error: { message: String(data.error), detail: data.detail ? String(data.detail) : '' } };
      return { value: data };
    }
    function later(done, err, value) { setTimeout(function () { done(err, value); }, 0); }
    var ICONS = ['console', 'handheld', 'hdmi', 'pc'], customList = null;
    /* The owner's own icons on the TV (c-playstation.png -> "c-playstation"), read once per start. */
    function customIcons() {
      var res;
      if (customList) return customList;
      res = call('customIcons');
      customList = (!res.error && Array.isArray(res.value) ? res.value : []).filter(function (c) {
        var m = c && c.metrics;
        return c && /^c-[a-z0-9-]{1,32}$/.test(c.id) && /^data:image\/(png|webp);base64,[A-Za-z0-9+\/=]+$/.test(c.url) && m &&
          [m.n, m.x, m.y, m.w, m.h, m.fill].every(function (v) { return typeof v === 'number' && isFinite(v); }) && m.w > 0 && m.h > 0;
      }).map(function (c) { return { id: c.id, url: c.url, metrics: c.metrics, name: typeof c.name === 'string' ? c.name.slice(0, 32) : c.id.slice(2) }; });
      return customList;
    }
    function hasIcon(id) { return ICONS.indexOf(id) >= 0 || customIcons().some(function (c) { return c.id === id; }); }
    function own(id) { return hasIcon(id) ? id : null; }
    /* Without a chosen icon, the input's name suggests one ("Ps5" -> console, "Switch" -> handheld). */
    function guessIcon(name) {
      if (/\b(ps ?[2-5]|playstation)\b/i.test(name)) return own('c-playstation') || 'console';
      if (/\b(switch|nintendo)\b/i.test(name)) return own('c-switch') || own('c-nintendo') || 'handheld';
      if (/\b(xbox)\b/i.test(name)) return own('c-xbox') || 'console';
      if (/\b(console|konsole)\b/i.test(name)) return 'console';
      if (/\b(steam ?deck|handheld)\b/i.test(name)) return 'handheld';
      if (/\b(pc|computer|laptop|mac|rechner)\b/i.test(name)) return 'pc';
      return 'hdmi';
    }
    function ask(name, payload, done) {
      var id = 'r' + (++replyN), res;
      replies[id] = done;
      payload.reply = id;
      res = call(name, JSON.stringify(payload));
      if (res.error) { delete replies[id]; later(done, res.error); }
    }
    function readInputs() {
      var res = call('inputs'), list = [], used = {};
      if (res.error) return res;
      (Array.isArray(res.value) ? res.value : []).forEach(function (raw, index) {
        var label = raw && typeof raw.label === 'string' ? raw.label : '', match = /HDMI\s*(\d+)/i.exec(label), n;
        if (!raw || typeof raw.id !== 'string') return;
        n = match ? Number(match[1]) : index + 1;
        while (used[n]) n++;
        used[n] = true;
        var name = (typeof raw.name === 'string' && raw.name.replace(/^\s+|\s+$/g, '')) || label || 'HDMI ' + n;
        list.push({ number: n, inputId: raw.id, label: label || 'HDMI ' + n, name: name,
          icon: hasIcon(raw.icon) ? raw.icon : guessIcon(name),
          connected: raw.connected !== false, active: !!raw.active });
      });
      list.sort(function (a, b) { return a.number - b.number; });
      return { value: list };
    }
    function inputFor(port) {
      var res = readInputs(), found = null;
      if (res.error) return res;
      res.value.some(function (item) { if (item.number === port) { found = item; return true; } return false; });
      return found ? { value: found } : { error: { message: 'This HDMI input is no longer available.' } };
    }
    function setSourceA(port, done) {
      var input = inputFor(port), res;
      if (input.error) { later(done, input.error); return; }
      res = call('setInput', input.value.inputId);
      later(done, res.error || null, res.error ? undefined : input.value);
    }
    function launchAppA(id, done) {
      var hdmi = /^hdmi\.(\d+)$/.exec(id), res;
      if (hdmi) { setSourceA(Number(hdmi[1]), done); return; }
      res = call('launch', byTizen[id] ? PACKAGES[byTizen[id]] || id : id);
      later(done, res.error || null);
    }
    function appsA(done) {
      var res = call('apps'), result = [], seen = {}, inputs;
      if (res.error) { later(done, res.error); return; }
      (Array.isArray(res.value) ? res.value : []).forEach(function (a) {
        if (!a || typeof a.pkg !== 'string' || !a.name || seen[a.pkg]) return;
        seen[a.pkg] = true;
        result.push({ appId: a.pkg, name: String(a.name), brand: byPackage[a.pkg] || '', icon: typeof a.icon === 'string' ? a.icon : '' });
      });
      inputs = readInputs();
      if (!inputs.error) inputs.value.forEach(function (input) {
        result.push({ appId: 'hdmi.' + input.number, name: input.name, brand: input.icon, icon: '' });
      });
      later(done, null, result);
    }
    /* Synchronous: read once while the first Home is built, before anything is drawn. */
    function defaultHome() {
      var res = call('apps'), installed = {}, list = [], inputs;
      if (!res.error && Array.isArray(res.value)) res.value.forEach(function (a) { if (a && typeof a.pkg === 'string') installed[a.pkg] = true; });
      ['netflix', 'youtube', 'disneyplus', 'primevideo', 'appletv', 'applemusic', 'stremio'].forEach(function (brand) {
        if (installed[PACKAGES[brand]] && list.length < 6) list.push({ id: brand, appId: PACKAGES[brand], name: brand, brand: '' });
      });
      inputs = readInputs();
      if (!inputs.error) inputs.value.forEach(function (input) {
        if (input.connected) list.push({ id: 'hdmi.' + input.number, appId: 'hdmi.' + input.number, name: input.name, brand: input.icon });
      });
      return list;
    }
    function setSourceIcon(port, icon, done) {
      var input = inputFor(port), res;
      if (input.error) { later(done, input.error); return; }
      if (!hasIcon(icon)) { later(done, { message: 'Unknown icon.' }); return; }
      res = call('setIcon', JSON.stringify({ input: input.value.inputId, icon: icon }));
      later(done, res.error || null);
    }
    function remoteKeys() { var res = call('remoteKeys'); return res.error || !res.value ? {} : res.value; }
    function learnKey(target, done) { ask('learnKey', { target: target }, done); }
    function remoteHelper() { var res = call('remoteHelper'); return res.error || !res.value ? null : { running: !!res.value.running, allowed: !!res.value.allowed }; }
    function packageOf(appId) { return byTizen[appId] ? PACKAGES[byTizen[appId]] || appId : appId; }
    /* Installed packages report whether they can be removed (pre-installed apps can only be turned off). */
    function appState(appId) {
      var res;
      if (/^hdmi\./.test(appId)) return null;
      res = call('appState', packageOf(appId));
      return res.error || !res.value ? null : { installed: !!res.value.installed, removable: !!res.value.removable };
    }
    function appInfo(appId, done) { var res = call('appInfo', packageOf(appId)); later(done, res.error || null); }
    /* Android shows its own confirmation; the reply says whether the app is really gone. */
    function uninstall(appId, done) {
      ask('uninstall', { pkg: packageOf(appId) }, function (err, data) { done(err, !err && !!(data && data.removed)); });
    }
    function renameSource(port, done) {
      var input = inputFor(port), id;
      if (input.error) { later(done, input.error); return; }
      id = 'r' + (++replyN);
      replies[id] = done;
      var res = call('rename', JSON.stringify({ reply: id, input: input.value.inputId, current: input.value.name, fallback: input.value.label }));
      if (res.error) { delete replies[id]; later(done, res.error); }
    }
    window.CleanFrameAndroidReply = function (id, raw) {
      var done = replies[id], data;
      if (!done) return;
      delete replies[id];
      try { data = JSON.parse(raw); } catch (err) { data = { error: 'The TV did not answer.' }; }
      if (data && data.error) done({ message: String(data.error), cancelled: !!data.cancelled });
      else done(null, data && typeof data.name === 'string' ? data.name : data || {});
    };
    function simple(name) { return function (done) { var res = call(name); later(done, res.error || null); }; }
    return {
      launch: function (brand, done) { if (!PACKAGES[brand]) { done({ message: 'This app has no launch target.' }); return; } launchAppA(PACKAGES[brand], done); },
      launchApp: launchAppA, art: null, home: simple('openHome'), settings: simple('openSettings'), apps: appsA,
      sources: function (done) { var res = readInputs(); later(done, res.error || null, res.error ? undefined : res.value); },
      setSource: setSourceA, cancelSource: function () {}, renameSource: renameSource, defaultHome: defaultHome,
      setSourceIcon: setSourceIcon, remoteKeys: remoteKeys, learnKey: learnKey,
      appState: appState, appInfo: appInfo, uninstall: uninstall, customIcons: customIcons, remoteHelper: remoteHelper,
      platform: { id: 'android', name: 'TV', home: 'Google TV Home', homeLine: 'Open the Google TV Home screen', summary: 'TV settings and remote buttons',
        /* The owner's own photos plus three of the bundled ones. */
        wallpapers: ['glacier', 'icecrystal', 'mossfield', 'blossom', 'alpine', 'summit', 'valley'],
        homeAvailable: function () { var res = call('homeAvailable'); return !res.error && !!(res.value && res.value.available); } }
    };
  }
  window.FrameDevice = window.CleanFrameAndroid ? androidDevice(window.CleanFrameAndroid) : tizenDevice;
}());
