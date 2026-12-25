// Runs Yosys (WebAssembly) off the main thread so the page stays responsive.
let yosys = null;
self.onmessage = async e => {
  const { args, files } = e.data;
  try {
    if (!yosys) yosys = await import('./vendor/yosys/bundle.js');
    let log = '';
    const dec = new TextDecoder();
    const out = await yosys.runYosys(args, files, {
      stdout: b => { if (b) log += dec.decode(b); },
      stderr: b => { if (b) log += dec.decode(b); },
      fetchProgress: p => self.postMessage({ progress: p.doneLength / Math.max(1, p.totalLength) })
    });
    const res = {};
    for (const k of Object.keys(out || {})) if (/\.txt$/.test(k)) res[k] = typeof out[k] === 'string' ? out[k] : dec.decode(out[k]);
    self.postMessage({ done: true, files: res, log: log.slice(-4000) });
  } catch (err) {
    self.postMessage({ done: true, error: String(err && err.message || err), log: '' });
  }
};
