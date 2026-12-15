// Loopback helper for the launcher when it runs under the LG-home app id (the RAM
// home takeover), where the page's own luna calls are not permitted. Fixed allowlist
// — never a pass-through. Runs as root (started from init.d); reachable on 127.0.0.1
// only. Unknown URIs get HTTP 501 so the page falls back to its direct luna bridge
// (used in normal, non-takeover mode).
var http = require('http');
var cp = require('child_process');
var fs = require('fs');

var PORT = 45621;
var LOGDIR = '/var/lib/webosbrew/logs';
try { fs.mkdirSync(LOGDIR, {recursive: true}); } catch (e) { /* ignore */ }
var LOG = LOGDIR + '/launcher-service.log';
function log(msg) { try { fs.appendFileSync(LOG, '[' + new Date().toISOString() + '] ' + msg + '\n'); } catch (e) { /* ignore */ } }
try { fs.writeFileSync('/tmp/launcher-service.pid', String(process.pid)); } catch (e) { /* ignore */ }

// Exactly the methods the launcher page calls; everything else is 501.
var ALLOW = [
  'luna://com.webos.applicationManager/launch',
  'luna://com.webos.applicationManager/getAppLoadStatus',
  'luna://com.webos.service.eim/getAllInputStatus',
  'luna://com.webos.service.systemservice/getPreferences'
];

// Live app list with icons, as one method (the page cannot list apps itself under the
// home-id takeover). Icons are read here, as root, and returned as data URIs.
function listApps(cb) {
  cp.execFile('luna-send', ['-n', '1', '-w', '6000', 'luna://com.webos.applicationManager/listLaunchPoints', '{}'],
    {timeout: 8000, maxBuffer: 4 << 20}, function (e, out) {
      var r = null;
      try { r = JSON.parse(out); } catch (x) { r = null; }
      if (!r || !r.launchPoints) { cb({returnValue: false, errorText: 'no launch points'}); return; }
      var points = r.launchPoints.map(function (p) {
        var icon = '';
        var path = p.largeIcon || p.icon || '';
        if (/^\/[A-Za-z0-9._\/+@-]+$/.test(path)) {
          try { icon = 'data:image/png;base64,' + fs.readFileSync(path).toString('base64'); } catch (x) { /* no icon */ }
        }
        return {id: p.id, title: p.title, iconUrl: icon || undefined};
      });
      cb({returnValue: true, points: points});
    });
}

function lunaCall(uri, params, cb) {
  cp.execFile('luna-send', ['-n', '1', '-w', '3000', uri, JSON.stringify(params || {})],
    {timeout: 3500, maxBuffer: 1 << 20}, function (e, out) {
      var r = null;
      try { r = JSON.parse(out); } catch (x) { r = null; }
      if (!r) r = {returnValue: false, errorText: 'no reply from ' + uri};
      cb(r);
    });
}

http.createServer(function (req, res) {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Content-Type', 'application/json');
  if (req.method === 'OPTIONS') { res.end('{}'); return; }
  if (req.method !== 'POST') { res.statusCode = 405; res.end('{"returnValue":false,"errorText":"POST only"}'); return; }
  var body = '';
  req.on('data', function (c) { body += c; if (body.length > 4096) req.destroy(); });
  req.on('end', function () {
    var p = {};
    try { p = JSON.parse(body || '{}'); } catch (e) { /* empty params */ }
    var uri = String(p.uri || '');
    if (uri === 'launcher://apps') {
      listApps(function (r) { log('call apps ok=' + (r.returnValue !== false)); res.end(JSON.stringify(r)); });
      return;
    }
    if (ALLOW.indexOf(uri) === -1) {
      res.statusCode = 501;
      res.end('{"returnValue":false,"errorText":"not supported by the launcher service"}');
      return;
    }
    lunaCall(uri, p.params, function (r) {
      log('call ' + uri.split('/').pop() + ' ok=' + (r.returnValue !== false));
      res.end(JSON.stringify(r));
    });
  });
}).listen(PORT, '127.0.0.1', function () { log('listening on 127.0.0.1:' + PORT); });
