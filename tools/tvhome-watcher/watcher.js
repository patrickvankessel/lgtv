// TV Home watcher — opens works.partridge.webos-launcher on the remote's HOME
// key, at boot, and after standby wake.
//
// Vendored from theboringhumane/theboringtv-lgwebos service/service.js (MIT,
// itself adapted from zzeppieri/webos-custom-home, MIT), trimmed to the watcher
// only and adapted for webos-launcher. Undo: remove the init.d hook
// (/var/lib/webosbrew/init.d/55-tvhome-watcher) and reboot.
//
// Usage: node watcher.js [--probe]
//   --probe: log raw key events (no launching) to discover HOME's keycode and
//            the input_event struct size on this TV.
var fs = require('fs');
var cp = require('child_process');

var APP_ID = 'works.partridge.webos-launcher';
// Under the RAM home takeover (45-launcher-as-home) the launcher runs as com.webos.app.home;
// either id counts as "home", and launches target whichever identity is active.
function mountActive() {
  try { return fs.readFileSync('/proc/mounts', 'utf8').indexOf(' /usr/palm/applications/com.webos.app.home ') !== -1; } catch (e) { return false; }
}
var HOME_IDS = [APP_ID, 'com.webos.app.home'];
var HOME_ID = mountActive() ? 'com.webos.app.home' : APP_ID;
var HOME_CODE = 773; // LG Magic Remote HOME (confirmed on 55UR8040; probe verifies per-TV)
var EVENT_SIZE = 16; // 32-bit struct input_event; probe verifies
var LOGDIR = '/var/lib/webosbrew/logs';
try { fs.mkdirSync(LOGDIR, {recursive: true}); } catch (e) { /* ignore */ }
var LOG = LOGDIR + '/tvhome-watcher.log';
var PROBE = process.argv.indexOf('--probe') !== -1;

function log(msg) { try { fs.appendFileSync(LOG, '[' + new Date().toISOString() + '] ' + msg + '\n'); } catch (e) { /* ignore */ } }
try { fs.writeFileSync('/tmp/tvhome-watcher.pid', String(process.pid)); } catch (e) { /* ignore */ }

function luna(uri, params) {
  cp.execFile('luna-send', ['-n', '1', uri, JSON.stringify(params || {})], {timeout: 8000}, function () {});
}

function launch(reason) {
  luna('luna://com.webos.applicationManager/launch', {id: HOME_ID});
  log('launch (' + reason + ')');
}

// After a HOME press: LG's own home opens (for web apps) and finishes animating in after any blind
// launch would, so instead of blind timing we sample the foreground app and launch TV Home only
// when LG home is actually in front. Never relaunch when TV Home is already in front (a relaunch
// restarts it — that was the flicker). If LG home never appears (native apps that swallow HOME),
// fall back to a launch at the end of the cycle.
var LG_HOME = 'com.webos.app.home';
var SAMPLES = [300, 800, 1500, 2500, 3500];
var cycleBusy = false;
function fgCheck(cb) {
  cp.execFile('luna-send', ['-n', '1', 'luna://com.webos.applicationManager/getForegroundAppInfo', '{}'], {timeout: 4000}, function (e, out) {
    var app = '';
    try { var j = JSON.parse(out); app = j.appId || (j.payload && j.payload.appId) || ''; } catch (x) { /* no reply */ }
    cb(app);
  });
}
function homeCycle(reason) {
  if (cycleBusy) return;
  cycleBusy = true; setTimeout(function () { cycleBusy = false; }, 3800);
  var done = false, idx = 0;
  function tick() {
    if (done) return;
    fgCheck(function (app) {
      if (done) return;
      if (HOME_IDS.indexOf(app) !== -1) { done = true; log(reason + ': already home, no-op'); return; }
      if (app === LG_HOME) { done = true; launch(reason + ': lg home in front'); return; }
      if (++idx < SAMPLES.length) setTimeout(tick, SAMPLES[idx] - SAMPLES[idx - 1]);
      else { done = true; log(reason + ': lg home never appeared (no action)'); }
    });
  }
  setTimeout(tick, SAMPLES[0]);
}

// Boot: two phases until the window ends.
//  1. Until the launcher has been seen once: launch it only over empty/boot screens.
//     If anything else is in front (e.g. a user app launched during the takeover
//     window), stand down — never yank the user out of an app.
//  2. After that: only cover LG home appearances (a pre-takeover HOME press) — never
//     fight the user's chosen apps or inputs.
var BOOT_SCREENS = ['', 'com.webos.app.inputcommon'];
var bootDeadline = Date.now() + 120000;
var bootLauncherSeen = false;
function bootLoop() {
  if (Date.now() > bootDeadline) { log('boot loop: window over'); return; }
  fgCheck(function (app) {
    if (HOME_IDS.indexOf(app) !== -1) {
      if (!bootLauncherSeen) log('boot loop: launcher in front');
      bootLauncherSeen = true;
    } else if (!bootLauncherSeen) {
      if (BOOT_SCREENS.indexOf(app) !== -1) {
        launch('boot');
      } else {
        bootLauncherSeen = true;
        log('boot loop: ' + app + ' in front; standing down (no launch)');
      }
    } else if (!mountActive() && app === 'com.webos.app.home') {
      launch('boot: cover lg home');
    }
    setTimeout(bootLoop, 5000);
  });
}
setTimeout(bootLoop, 2000);

// Poll every input device without blocking (blocking reads would use up libuv's thread pool).
// Devices are re-scanned periodically: at early boot not every event device exists yet, and a
// missed device means the HOME fallback is blind for the rest of the boot.
var fds = [];
var opened = {};
function openDevices() {
  try {
    fs.readdirSync('/dev/input').filter(function (f) { return f.indexOf('event') === 0; }).forEach(function (f) {
      if (opened[f]) return;
      try { fds.push(fs.openSync('/dev/input/' + f, fs.constants.O_RDONLY | fs.constants.O_NONBLOCK)); opened[f] = 1; } catch (e) { /* retry on next scan */ }
    });
  } catch (e) { log('readdir /dev/input: ' + e.message); }
}
function watchAll() {
  openDevices();
  log('watching ' + fds.length + ' input devices' + (PROBE ? ' (probe)' : ''));
  setInterval(openDevices, 30000);
  var buf = Buffer.alloc(1024);
  var probed = 0;
  setInterval(function () {
    for (var i = 0; i < fds.length; i++) {
      var n = 0;
      try { n = fs.readSync(fds[i], buf, 0, buf.length, null); } catch (e) { continue; } // EAGAIN = nothing waiting
      if (PROBE && n > 0 && probed < 40) {
        probed++;
        log('raw n=' + n + ' hex=' + buf.slice(0, Math.min(n, 48)).toString('hex'));
        for (var o1 = 0; o1 + 16 <= n; o1 += 16) log('  s16 type=' + buf.readUInt16LE(o1 + 8) + ' code=' + buf.readUInt16LE(o1 + 10) + ' val=' + buf.readInt32LE(o1 + 12));
        for (var o2 = 0; o2 + 24 <= n; o2 += 24) log('  s24 type=' + buf.readUInt16LE(o2 + 16) + ' code=' + buf.readUInt16LE(o2 + 18) + ' val=' + buf.readInt32LE(o2 + 20));
      }
      for (var off = 0; off + EVENT_SIZE <= n; off += EVENT_SIZE) {
        if (buf.readUInt16LE(off + 8) !== 1 || buf.readInt32LE(off + 12) !== 1) continue; // EV_KEY press only
        var code = buf.readUInt16LE(off + 10);
        if (PROBE) { log('key press code=' + code); continue; }
        if (code === HOME_CODE) homeCycle('home-key');
      }
    }
  }, 16);
}

// Waking from standby doesn't rerun the startup hook, but this process is frozen during standby,
// so a big gap in a 1s heartbeat means the TV just woke: reopen TV Home as the UI returns.
var last = Date.now();
setInterval(function () {
  var now = Date.now(), gap = now - last; last = now;
  if (gap > 10000) {
    log('wake after ~' + Math.round(gap / 1000) + 's');
    homeCycle('wake');
  }
}, 1000);

// Helper liveness: nothing supervises launcher-service.js after init.d. If the loopback
// helper dies mid-session, home breaks until the app restarts — check + restart it.
setInterval(function () {
  var ok = false;
  try { ok = fs.readFileSync('/proc/net/tcp', 'utf8').indexOf('0100007F:B235 00000000:0000 0A') !== -1; } catch (e) { /* ignore */ }
  if (!ok) {
    log('helper not listening; restarting via init.d hook');
    cp.execFile('sh', ['/var/lib/webosbrew/init.d/42-launcher-service'], function () {});
  }
}, 30000);

log('start pid=' + process.pid + ' probe=' + PROBE + ' home=' + HOME_ID);
if (!PROBE) bootLoop();
watchAll();
