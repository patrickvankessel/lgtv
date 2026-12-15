// sink-trap.js — logs connections that hit the blocked-domain sinks (loopback).
// Run on the TV: nohup node /tmp/sink-trap.js &
// Logs one line per connection: time, local port, remote, first bytes as hex
// (TLS ClientHello / HTTP request). Decode SNI/Host offline.
var net = require('net');
var fs = require('fs');
var LOG = '/var/lib/webosbrew/logs/sink-trap.log';

function log(line) {
  try { fs.appendFileSync(LOG, line + '\n'); } catch (e) {}
}

function handle(sock) {
  var local = sock.localPort;
  var remote = sock.remoteAddress + ':' + sock.remotePort;
  var t = new Date().toISOString();
  var buf = Buffer.alloc(0);
  var done = false;
  function finish(tag) {
    if (done) return;
    done = true;
    var hex = buf.slice(0, 240).toString('hex');
    log(t + ' port=' + local + ' from=' + remote + ' ' + tag + ' len=' + buf.length + ' hex=' + hex);
    try { sock.destroy(); } catch (e) {}
  }
  sock.on('data', function (d) {
    buf = Buffer.concat([buf, d]);
    if (buf.length >= 200) finish('data');
  });
  sock.on('error', function () {});
  sock.on('close', function () { if (!done) finish('closed'); });
  setTimeout(function () { finish('timeout'); }, 4000);
}

function listen(port, host) {
  var s = net.createServer(handle);
  s.on('error', function (e) { log('listen-error ' + host + ':' + port + ' ' + e.message); });
  s.listen(port, host, function () { log('listening ' + host + ':' + port); });
}

listen(443, '127.0.0.1');
listen(80, '127.0.0.1');
listen(443, '::1');
listen(80, '::1');
log('sink-trap up ' + new Date().toISOString());
