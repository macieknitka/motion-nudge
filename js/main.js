// Motion Nudge - panel side.
// Buttons in the panel, plus a local HTTP endpoint (127.0.0.1 only) for the MIDI script:
//   GET http://127.0.0.1:37710/adjust?dx=-5&dy=0&ds=0&dr=0&de=0.25   (de = exposure change, optional)
var PORT = 37710;
var statusEl = document.getElementById('status');

function show(res) {
  var parts = String(res).split('|');
  statusEl.className = parts[0] === 'OK' ? '' : 'err';
  statusEl.textContent = parts[1] || res;
}

function adjust(dx, dy, ds, dr, de, cb) {
  var args = [dx, dy, ds, dr, de].map(function (n) { return Number(n) || 0; }).join(',');
  window.__adobe_cep__.evalScript('adjustMotion(' + args + ')', function (res) {
    show(res);
    if (cb) cb(res);
  });
}

function step() { return Number(document.getElementById('step').value) || 5; }

Array.prototype.forEach.call(document.querySelectorAll('button[data-d]'), function (b) {
  b.addEventListener('click', function () {
    var d = b.getAttribute('data-d').split(',');
    adjust(d[0] * step(), d[1] * step(), 0, 0, 0);
  });
});

try {
  var http = require('http');
  var url = require('url');
  var server = http.createServer(function (req, res) {
    var q = url.parse(req.url, true);
    if (q.pathname !== '/adjust' && q.pathname !== '/nudge') { res.writeHead(404); res.end('not found'); return; }
    adjust(q.query.dx, q.query.dy, q.query.ds, q.query.dr, q.query.de, function (r) {
      res.writeHead(String(r).indexOf('OK') === 0 ? 200 : 409, { 'Content-Type': 'text/plain' });
      res.end(String(r));
    });
  });
  server.on('error', function (err) {
    document.getElementById('srv').textContent = 'MIDI endpoint error: ' + err.message;
  });
  server.listen(PORT, '127.0.0.1', function () {
    document.getElementById('srv').textContent = 'MIDI endpoint on port ' + PORT;
  });
} catch (e) {
  document.getElementById('srv').textContent = 'Node not available: ' + e.message;
}
