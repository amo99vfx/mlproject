// CircuitPilot AI service worker: network first, cached copy when offline.
const CACHE = 'circuitpilot-v5';
const CORE = ['./', './index.html', './manifest.json', './icon-192.png', './icon-512.png',
  './cp-shell.js', './cp-modules.css', './designer.js', './verify.js', './validation.js', './guide.js', './yosys-worker.js',
  './circuitpilot_web.json', './validation.json', './processor_designs.json', './processor_models.json',
  './assets/automl_compare.png', './assets/val_groupcv.png', './assets/val_classifier.png', './assets/spm_openlane.v',
  './colab/CircuitPilot_Flow.ipynb'];
self.addEventListener('install', e => { e.waitUntil(caches.open(CACHE).then(c => Promise.all(CORE.map(u => c.add(u).catch(() => {}))))); self.skipWaiting(); });
self.addEventListener('activate', e => e.waitUntil(
  caches.keys().then(ks => Promise.all(ks.filter(k => k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim())));
self.addEventListener('fetch', e => {
  if (e.request.method !== 'GET' || new URL(e.request.url).origin !== location.origin) return;
  e.respondWith(fetch(e.request).then(r => { if (r.ok) { const cp = r.clone(); caches.open(CACHE).then(c => c.put(e.request, cp)); } return r; })
    .catch(() => caches.match(e.request).then(m => m || caches.match('./index.html'))));
});
