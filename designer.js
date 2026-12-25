/* CircuitPilot AI - Processor Designer tab
   Runs the boosted-tree models trained in MATLAB (processor_models.json,
   written by CircuitPilot_DesignerExport.m) to propose a NEW RocketChip
   processor for any set of requirements, and exports it for Chipyard /
   OpenROAD. Official MATLAB results for the three preset profiles are read
   from processor_designs.json (CircuitPilot_ProcessorDesigner.m) if present. */
(function () {
  'use strict';
  const $ = id => document.getElementById(id);
  const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
  const fmt = (x, d = 0) => Number(x).toLocaleString('en-US', { minimumFractionDigits: d, maximumFractionDigits: d });
  const pct = x => (x > 0 ? '+' : '') + x.toFixed(1) + '%';
  const arr = x => Array.isArray(x) ? x : [x];
  const LABEL = { nRAS: 'Return-address stack', nBTBEntries: 'Branch target buffer', nBHTEntries: 'Branch history table',
    nICacheSets: 'I-cache sets', nICacheWays: 'I-cache ways', nICacheTLBWays: 'I-TLB ways', MulDivUnroll: 'Mul/div unroll',
    useVM: 'Virtual memory (MMU)', nDCacheSets: 'D-cache sets', nDCacheWays: 'D-cache ways', nDCacheTLBWays: 'D-TLB ways', nMSHRs: 'MSHRs' };
  const PRESETS = {
    iot:   { name: 'IoT sensor node', freq: 100, minI: 2, minD: 2, vm: 0, btb: 0, bht: 0, goal: 'power' },
    linux: { name: 'Linux edge device', freq: 800, minI: 8, minD: 8, vm: 1, btb: 28, bht: 0, goal: 'balanced' },
    hp:    { name: 'High-performance core', freq: 1600, minI: 16, minD: 16, vm: 1, btb: 28, bht: 512, goal: 'capability' } };
  const GOALS = { power: 'Lowest power', area: 'Smallest area', balanced: 'Balanced area + power', capability: 'Most capability, then cheapest' };

  let M = null, OFFICIAL = null, last = null;

  // ---------- UI ----------
  function inject() {
    const nav = $('nav'), app = $('app');
    if (!nav || !app || $('p-design')) return;
    const btn = document.createElement('button');
    btn.dataset.p = 'design'; btn.textContent = 'Processor Designer';
    nav.insertBefore(btn, nav.querySelector('[data-p="models"]'));
    btn.onclick = () => {
      document.querySelectorAll('#nav button').forEach(x => x.classList.toggle('on', x === btn));
      document.querySelectorAll('.page').forEach(p => p.classList.toggle('on', p.id === 'p-design'));
    };
    nav.querySelectorAll('button').forEach(b => { if (b !== btn) b.addEventListener('click', () => btn.classList.remove('on')); });
    const st = document.createElement('style');
    st.textContent = `
      #p-design .dgrid{display:grid;grid-template-columns:minmax(260px,330px) 1fr;gap:16px}
      @media(max-width:860px){#p-design .dgrid{grid-template-columns:1fr}}
      #p-design label{display:block;font-size:13px;color:var(--text-2);margin:10px 0 4px}
      #p-design select,#p-design input{width:100%;background:var(--surface-2);color:var(--text);border:1px solid var(--line);border-radius:8px;padding:8px;font:inherit}
      #p-design .row2{display:grid;grid-template-columns:1fr 1fr;gap:8px}
      #p-design table{width:100%;border-collapse:collapse;font-size:13px}
      #p-design td,#p-design th{padding:6px 8px;border-bottom:1px solid var(--line);text-align:left}
      #p-design th{color:var(--text-2);font-weight:600}
      #p-design td.n{text-align:right;font-variant-numeric:tabular-nums}
      #p-design .hero{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:10px;margin:12px 0}
      #p-design .hero div{background:var(--surface-2);border-radius:10px;padding:12px}
      #p-design .hero b{display:block;font-size:22px}
      #p-design .hero span{font-size:12px;color:var(--text-2)}
      #p-design .tag{display:inline-block;padding:2px 8px;border-radius:999px;font-size:12px;font-weight:600}
      #p-design .hi{background:#0aac2333;color:var(--good)} #p-design .mid{background:#fbb31533;color:var(--warn)} #p-design .lo{background:#dc3c3d33;color:var(--crit)}
      #p-design .presets{display:flex;gap:6px;flex-wrap:wrap}
      #p-design .presets button{flex:1;min-width:90px}
      #p-design canvas{width:100%;height:300px;background:var(--surface-2);border-radius:10px}
      #p-design .bar{height:6px;background:var(--surface-2);border-radius:3px;overflow:hidden;margin-top:8px}
      #p-design .bar i{display:block;height:100%;width:0;background:var(--accent)}
      #p-design .actions{display:flex;gap:8px;flex-wrap:wrap;margin-top:12px}`;
    document.head.appendChild(st);
    const sec = document.createElement('section');
    sec.className = 'page'; sec.id = 'p-design';
    sec.innerHTML = `
      <div class="card"><h2>Processor Designer</h2>
        <p class="lead">Give the requirements of an application. CircuitPilot searches the RocketChip design space (3,456,000 combinations of 12 settings, only 200 ever built) with the boosted-tree models trained in MATLAB on 797 real layouts, and proposes a <b>new processor</b> that is not in the data.</p>
        <div id="dStatus" class="note">Loading the MATLAB-trained models...</div></div>
      <div class="dgrid">
        <div class="card">
          <b>Use case</b>
          <div class="presets" style="margin-top:8px">
            <button class="btn ghost" data-pre="iot">IoT</button><button class="btn ghost" data-pre="linux">Linux edge</button><button class="btn ghost" data-pre="hp">High-perf</button></div>
          <label for="dFreq">Clock</label><select id="dFreq"></select>
          <div class="row2"><div><label for="dMinI">Min I-cache</label><select id="dMinI"></select></div>
            <div><label for="dMinD">Min D-cache</label><select id="dMinD"></select></div></div>
          <label for="dVM">Virtual memory (needed for Linux)</label><select id="dVM"><option value="0">Not required</option><option value="1">Required</option></select>
          <div class="row2"><div><label for="dBTB">Min branch target buffer</label><select id="dBTB"></select></div>
            <div><label for="dBHT">Min branch history</label><select id="dBHT"></select></div></div>
          <div class="row2"><div><label for="dMaxA">Max area (µm², optional)</label><input id="dMaxA" type="number" min="0" placeholder="no limit"></div>
            <div><label for="dMaxP">Max power (mW, optional)</label><input id="dMaxP" type="number" min="0" step="0.1" placeholder="no limit"></div></div>
          <label for="dGoal">Goal</label><select id="dGoal"></select>
          <button id="dRun" class="btn primary" style="width:100%;margin-top:14px" disabled>Design a new processor</button>
          <div class="bar"><i id="dProg"></i></div>
          <p class="note" id="dSpace" style="margin-top:8px"></p>
        </div>
        <div id="dOut"><div class="card empty">Pick a use case and press <b>Design a new processor</b>.</div></div>
      </div>`;
    const how = $('p-how');
    app.insertBefore(sec, how || null);
  }

  function fillControls() {
    const v = M.vals, opt = (el, list, f = x => x) => { el.innerHTML = list.map(x => `<option value="${x}">${f(x)}</option>`).join(''); };
    opt($('dFreq'), M.freqs, f => `${f} MHz  (timing met by ${(100 * M.pTiming[M.freqs.indexOf(f)]).toFixed(1)}% of real chips)`);
    opt($('dMinI'), [2, 4, 8, 16], x => x + ' KB'); opt($('dMinD'), [2, 4, 8, 16], x => x + ' KB');
    opt($('dBTB'), arr(v[1]), x => x == 0 ? 'Any (incl. none)' : '≥ ' + x + ' entries');
    opt($('dBHT'), arr(v[2]), x => x == 0 ? 'Any (incl. none)' : '≥ ' + x + ' entries');
    opt($('dGoal'), Object.keys(GOALS), g => GOALS[g]);
    document.querySelectorAll('#p-design [data-pre]').forEach(b => b.onclick = () => setPreset(b.dataset.pre));
    ['dFreq', 'dMinI', 'dMinD', 'dVM', 'dBTB', 'dBHT', 'dMaxA', 'dMaxP'].forEach(id => $(id).addEventListener('change', showSpace));
    $('dRun').onclick = run;
    setPreset('linux');
  }
  function setPreset(k) {
    const p = PRESETS[k];
    $('dFreq').value = p.freq; $('dMinI').value = p.minI; $('dMinD').value = p.minD; $('dVM').value = p.vm;
    $('dBTB').value = p.btb; $('dBHT').value = p.bht; $('dGoal').value = p.goal; $('dMaxA').value = ''; $('dMaxP').value = '';
    document.querySelectorAll('#p-design [data-pre]').forEach(b => b.classList.toggle('primary', b.dataset.pre === k));
    showSpace();
  }
  function req() {
    const n = id => $(id).value === '' ? Infinity : +$(id).value;
    return { freq: +$('dFreq').value, minI: +$('dMinI').value, minD: +$('dMinD').value, vm: +$('dVM').value,
      btb: +$('dBTB').value, bht: +$('dBHT').value, maxA: n('dMaxA'), maxP: n('dMaxP'), goal: $('dGoal').value };
  }

  // ---------- model (exact MATLAB trees) ----------
  function prepModel(e) {
    const trees = e.trees.map(t => {
      const f = arr(t.f), c = arr(t.c), l = arr(t.l), r = arr(t.r), v = arr(t.v), b = arr(t.b);
      return { f: Int16Array.from(f, x => x - 1), c: Float64Array.from(c, x => x == null ? 0 : x), l: Int32Array.from(l, x => x - 1),
        r: Int32Array.from(r, x => x - 1), v: Float64Array.from(v), b: Uint8Array.from(b) };
    });
    return { trees, w: Float64Array.from(arr(e.w)), a: e.a, b: e.b, log: !!e.log };
  }
  function predict(m, x) {
    let s = 0;
    for (let t = 0; t < m.trees.length; t++) {
      const T = m.trees[t]; let n = 0;
      while (T.b[n]) n = x[T.f[n]] < T.c[n] ? T.l[n] : T.r[n];
      s += m.w[t] * T.v[n];
    }
    const y = m.a + m.b * s;
    return m.log ? Math.pow(10, y) / 1e6 : y;      // power: log10(nW) -> mW
  }
  function selfTest() {
    const st = M.selftest; let ea = 0, ep = 0;
    st.X.forEach((x, i) => {
      ea = Math.max(ea, Math.abs(predict(M.A, x) - st.area[i]) / st.area[i]);
      ep = Math.max(ep, Math.abs(predict(M.P, x) - st.power_mW[i]) / st.power_mW[i]);
    });
    return { ea: 100 * ea, ep: 100 * ep, n: st.X.length };
  }

  // ---------- design space ----------
  const KB = (s, w) => s * w * 64 / 1024;
  function capability(p) {
    const I = KB(p[3], p[4]), D = KB(p[8], p[9]);
    const x = [Math.log2(I), Math.log2(D), Math.log2(1 + p[1]), Math.log2(1 + p[2]), Math.log2(1 + p[0]), p[11], p[6]];
    const lo = [1, 1, 0, 0, 0, 1, 4], hi = [4, 4, Math.log2(57), Math.log2(1025), Math.log2(13), 3, 8];
    return x.reduce((s, v, i) => s + (v - lo[i]) / (hi[i] - lo[i]), 0) / x.length;
  }
  function groups(r) {
    const v = M.vals.map(arr);
    const pairs = (si, wi, min) => { const o = []; v[si].forEach(s => v[wi].forEach(w => { if (KB(s, w) >= min) o.push([s, w]); })); return o; };
    return [v[0], v[1].filter(x => x >= r.btb), v[2].filter(x => x >= r.bht), pairs(3, 4, r.minI), v[5], v[6],
      v[7].filter(x => x >= r.vm), pairs(8, 9, r.minD), v[10], v[11]];
  }
  function decode(g, idx) {                       // index -> 12 settings
    const p = new Array(12); let k = idx;
    const pick = j => { const n = g[j].length, q = k % n; k = Math.floor(k / n); return g[j][q]; };
    p[0] = pick(0); p[1] = pick(1); p[2] = pick(2); [p[3], p[4]] = pick(3); p[5] = pick(4); p[6] = pick(5);
    p[7] = pick(6); [p[8], p[9]] = pick(7); p[10] = pick(8); p[11] = pick(9);
    return p;
  }
  const spaceSize = g => g.reduce((s, a) => s * a.length, 1);
  function showSpace() {
    if (!M) return;
    const n = spaceSize(groups(req()));
    $('dSpace').textContent = `${fmt(n)} candidate processors meet these settings` + (n > 150000 ? ' — searching a random 150,000 of them, then refining the best.' : ' — all will be checked.');
  }
  const keyOf = p => p.join(',');

  // ---------- search ----------
  function run() {
    const r = req(), g = groups(r), N = spaceSize(g), fi = M.freqs.indexOf(r.freq), lf = Math.log10(r.freq);
    if (!N) { $('dOut').innerHTML = '<div class="card empty">No combination meets these settings.</div>'; return; }
    const realKeys = new Set(M.real.P.map(keyOf));
    // best real processor meeting the requirements (measured)
    const R = M.real, realOK = [];
    R.P.forEach((p, i) => {
      const A = R.A[i][fi], W = R.W[i][fi];
      if (A == null || W == null || isNaN(A)) return;
      if (KB(p[3], p[4]) >= r.minI && KB(p[8], p[9]) >= r.minD && p[7] >= r.vm && p[1] >= r.btb && p[2] >= r.bht && A <= r.maxA && W <= r.maxP)
        realOK.push({ i, p, A, W, C: capability(p), wns: R.WNS[i][fi] });
    });
    const exhaustive = N <= 150000, total = exhaustive ? N : 150000;
    const cand = []; let done = 0, refA = null, refW = null;
    if (realOK.length) { refA = Math.min(...realOK.map(o => o.A)); refW = Math.min(...realOK.map(o => o.W)); }
    $('dRun').disabled = true;
    const seen = new Set();
    function evalP(p) {
      const k = keyOf(p);
      if (realKeys.has(k) || seen.has(k)) return; seen.add(k);
      const x = p.concat([lf]), A = predict(M.A, x), W = predict(M.P, x);
      if (A > r.maxA || W > r.maxP) return;
      cand.push({ p, A, W, C: capability(p) });
    }
    function step() {
      const end = Math.min(done + 4000, total);
      for (; done < end; done++) evalP(decode(g, exhaustive ? done : Math.floor(Math.random() * N)));
      $('dProg').style.width = (100 * done / total * (exhaustive ? 1 : 0.85)) + '%';
      if (done < total) return setTimeout(step, 0);
      if (!exhaustive) refine();
      finish();
    }
    function fixRefs() {
      if (refA == null) { refA = Infinity; refW = Infinity; cand.forEach(c => { if (c.A < refA) refA = c.A; if (c.W < refW) refW = c.W; }); }
    }
    function score(o) {
      const a = refA, w = refW;
      if (r.goal === 'power') return o.W / w;
      if (r.goal === 'area') return o.A / a;
      if (r.goal === 'balanced') return o.A / a + o.W / w;
      return -o.C + 0.25 * (o.A / a + o.W / w);
    }
    function refine() {                            // local search around the best sampled designs
      fixRefs(); cand.forEach(o => o.s = score(o));
      const allowed = j => g[j];
      for (let round = 0; round < 3; round++) {
        cand.forEach(o => { if (o.s == null) o.s = score(o); });
        cand.sort((x, y) => x.s - y.s);
        cand.slice(0, 25).forEach(o => {
          const base = o.p;
          const tryP = p => evalP(p);
          [[0, 0], [1, 1], [2, 2], [5, 4], [6, 5], [7, 6], [10, 8], [11, 9]].forEach(([pi, gj]) => allowed(gj).forEach(val => { const p = base.slice(); p[pi] = val; tryP(p); }));
          g[3].forEach(([s, w]) => { const p = base.slice(); p[3] = s; p[4] = w; tryP(p); });
          g[7].forEach(([s, w]) => { const p = base.slice(); p[8] = s; p[9] = w; tryP(p); });
        });
      }
    }
    function finish() {
      $('dProg').style.width = '100%'; $('dRun').disabled = false;
      if (!cand.length) { $('dOut').innerHTML = '<div class="card empty">No new processor fits these limits. Relax the area or power budget.</div>'; return; }
      fixRefs(); cand.forEach(o => o.s = score(o));
      cand.sort((x, y) => x.s - y.s);
      const best = cand[0];
      const realBest = realOK.length ? realOK.map(o => ({ ...o, s: score(o) })).sort((x, y) => x.s - y.s)[0] : null;
      // nearest real processors (confidence + neighbour check)
      const ham = R.P.map((p, i) => ({ i, d: p.reduce((s, v, j) => s + (v !== best.p[j]), 0) })).sort((x, y) => x.d - y.d);
      const pareto = paretoFront(cand);
      last = { r, best, realBest, ham, pareto, cand, realOK, searched: seen.size, exhaustive, N, fi };
      render(last);
    }
    step();
  }
  function paretoFront(c) {
    const s = c.slice().sort((x, y) => x.A - y.A || x.W - y.W), f = []; let bw = Infinity;
    s.forEach(o => { if (o.W < bw) { f.push(o); bw = o.W; } });
    return f;
  }

  // ---------- render ----------
  function conf(d) { return d <= 2 ? ['hi', 'High', 'very close to real designs'] : d <= 4 ? ['mid', 'Medium', 'a few settings away from real designs'] : ['lo', 'Low', 'far from any real design — verify before trusting']; }
  function render(L) {
    const { r, best, realBest, ham, pareto, fi } = L, R = M.real, near = ham[0].d, [cc, ct, cx] = conf(near);
    const off = presetKey(r) && OFFICIAL ? OFFICIAL.find(o => o.profile === PRESETS[presetKey(r)].name) : null;
    const dA = realBest ? 100 * (best.A - realBest.A) / realBest.A : null, dW = realBest ? 100 * (best.W - realBest.W) / realBest.W : null;
    const setRows = M.arch.map((a, j) => `<tr><td>${LABEL[a] || a}</td><td class="n">${best.p[j]}</td><td class="n">${a}</td></tr>`).join('');
    const nbRows = ham.slice(0, 3).map(h => {
      const i = h.i, diff = M.arch.filter((a, j) => R.P[i][j] !== best.p[j]).map(a => LABEL[a] || a).join(', ');
      const A = R.A[i][fi], W = R.W[i][fi], S = R.WNS[i][fi];
      return `<tr><td>${esc(R.names[i])}</td><td class="n">${h.d}</td><td>${esc(diff)}</td><td class="n">${A == null || isNaN(A) ? '–' : fmt(A)}</td><td class="n">${W == null || isNaN(W) ? '–' : fmt(W, 2)}</td><td class="n">${S == null || isNaN(S) ? '–' : S.toFixed(3)}</td></tr>`;
    }).join('');
    const parRows = pareto.slice(0, 8).map((o, k) => `<tr><td>${k + 1}</td><td class="n">${fmt(o.A)}</td><td class="n">${fmt(o.W, 2)}</td><td class="n">${o.C.toFixed(2)}</td><td class="n">${KB(o.p[3], o.p[4])} / ${KB(o.p[8], o.p[9])} KB</td></tr>`).join('');
    $('dOut').innerHTML = `
      <div class="card"><h2>New processor for: ${esc(presetKey(r) ? PRESETS[presetKey(r)].name : 'custom requirements')} @ ${r.freq} MHz</h2>
        <div class="hero">
          <div><span>Predicted area</span><b>${fmt(best.A)} µm²</b><span>${dA == null ? 'no real chip meets these requirements' : pct(dA) + ' vs best real'}</span></div>
          <div><span>Predicted power</span><b>${fmt(best.W, 2)} mW</b><span>${dW == null ? '' : pct(dW) + ' vs best real'}</span></div>
          <div><span>Caches (I / D)</span><b>${KB(best.p[3], best.p[4])} / ${KB(best.p[8], best.p[9])} KB</b><span>capability ${best.C.toFixed(2)} (proxy)</span></div>
          <div><span>Confidence</span><b><span class="tag ${cc}">${ct}</span></b><span>${near} setting${near === 1 ? '' : 's'} from the nearest real chip: ${cx}</span></div>
        </div>
        <p class="note">${realBest ? `Best real processor meeting the same requirements: <b>${esc(R.names[realBest.i])}</b> — measured ${fmt(realBest.A)} µm², ${fmt(realBest.W, 2)} mW, WNS ${realBest.wns.toFixed(3)} ns.` : 'No real processor meets these requirements, so the comparison is against predictions only.'}
          Timing at ${r.freq} MHz was met by ${(100 * M.pTiming[L.fi]).toFixed(1)}% of the real processors (WNS is not predicted from the architecture).
          ${L.exhaustive ? `All ${fmt(L.searched)} new candidates were checked.` : `${fmt(L.searched)} of ${fmt(L.N)} candidates were checked (random sample + local refinement); the MATLAB Processor Designer searches all of them.`}</p>
        ${off ? `<p class="note"><b>Official MATLAB result for this profile:</b> area ${pct(off.areaChangePct)}, power ${pct(off.powerChangePct)} vs ${esc(off.bestReal)}; blind test (best ${off.blindHidden} real chips hidden): area error ${off.blindAreaErrMean.toFixed(1)}%, power error ${off.blindPowerErrMean.toFixed(1)}%.</p>` : ''}
        <div class="actions"><button class="btn primary" id="xScala">Chipyard config (.scala)</button><button class="btn ghost" id="xSpec">Design spec (.json)</button><button class="btn ghost" id="xGuide">Build guide: RTL → OpenROAD</button></div>
      </div>
      <div class="two" style="display:grid;grid-template-columns:1fr 1fr;gap:16px">
        <div class="card"><b>Settings of the new processor</b><table><tr><th>Setting</th><th>Value</th><th>Parameter</th></tr>${setRows}</table></div>
        <div class="card"><b>Neighbour check — closest real processors</b>
          <table><tr><th>Real chip</th><th>Diff</th><th>Different settings</th><th>Area</th><th>mW</th><th>WNS</th></tr>${nbRows}</table>
          <p class="note">If the new design is close to real chips with similar measured values, the prediction is consistent.</p></div>
      </div>
      <div class="card"><b>Trade-offs: Pareto front</b> <span class="note">(no other candidate is both smaller and lower-power)</span>
        <canvas id="dPlot" width="900" height="300"></canvas>
        <table style="margin-top:10px"><tr><th>#</th><th>Area µm²</th><th>Power mW</th><th>Capability</th><th>I / D cache</th></tr>${parRows}</table></div>`;
    $('xScala').onclick = () => download(scala(best.p), 'CircuitPilotRocketConfig.scala');
    $('xSpec').onclick = () => download(JSON.stringify(spec(L), null, 2), 'circuitpilot_processor_spec.json');
    $('xGuide').onclick = () => download(guide(L), 'BUILD_GUIDE_RocketChip_to_OpenROAD.md');
    plot(L);
  }
  function presetKey(r) { return Object.keys(PRESETS).find(k => { const p = PRESETS[k]; return p.freq === r.freq && p.minI === r.minI && p.minD === r.minD && p.vm === r.vm && p.btb === r.btb && p.bht === r.bht && p.goal === r.goal && !isFinite(r.maxA) && !isFinite(r.maxP); }); }

  function plot(L) {
    const cv = $('dPlot'); if (!cv) return;
    const dpr = window.devicePixelRatio || 1, W = cv.clientWidth, H = 300;
    cv.width = W * dpr; cv.height = H * dpr; const c = cv.getContext('2d'); c.scale(dpr, dpr);
    const css = n => getComputedStyle(document.documentElement).getPropertyValue(n).trim();
    const pts = L.cand.length > 3000 ? L.cand.filter((_, i) => i % Math.ceil(L.cand.length / 3000) === 0) : L.cand;
    const all = pts.concat(L.realOK), xs = all.map(o => o.A), ys = all.map(o => o.W);
    const x0 = Math.min(...xs), x1 = Math.max(...xs), y0 = Math.min(...ys), y1 = Math.max(...ys);
    const m = { l: 56, r: 12, t: 10, b: 34 }, X = v => m.l + (v - x0) / ((x1 - x0) || 1) * (W - m.l - m.r), Y = v => H - m.b - (v - y0) / ((y1 - y0) || 1) * (H - m.t - m.b);
    c.fillStyle = css('--text-3'); c.font = '11px system-ui'; c.strokeStyle = css('--line');
    for (let k = 0; k <= 4; k++) { const yv = y0 + (y1 - y0) * k / 4, xv = x0 + (x1 - x0) * k / 4;
      c.beginPath(); c.moveTo(m.l, Y(yv)); c.lineTo(W - m.r, Y(yv)); c.stroke();
      c.fillText(yv.toFixed(1), 6, Y(yv) + 4); c.fillText(fmt(xv), X(xv) - 18, H - 14); }
    c.fillText('area µm² →', W - 80, H - 2); c.save(); c.translate(12, m.t + 60); c.rotate(-Math.PI / 2); c.fillText('power mW →', 0, 0); c.restore();
    c.fillStyle = css('--seq-0') || '#2a3446'; c.globalAlpha = 0.9;
    pts.forEach(o => { c.fillStyle = '#4a5a78'; c.fillRect(X(o.A) - 1, Y(o.W) - 1, 2, 2); });
    c.globalAlpha = 1; c.strokeStyle = css('--accent'); c.lineWidth = 2; c.beginPath();
    L.pareto.forEach((o, i) => i ? c.lineTo(X(o.A), Y(o.W)) : c.moveTo(X(o.A), Y(o.W))); c.stroke();
    c.fillStyle = css('--good'); L.realOK.forEach(o => { c.beginPath(); c.arc(X(o.A), Y(o.W), 4, 0, 7); c.fill(); });
    c.fillStyle = css('--warn'); c.beginPath(); c.arc(X(L.best.A), Y(L.best.W), 7, 0, 7); c.fill();
    c.fillStyle = css('--good'); c.fillText('● real chips meeting requirements', m.l + 6, m.t + 12);
    c.fillStyle = css('--warn'); c.fillText('● new design', m.l + 210, m.t + 12); c.fillStyle = css('--accent'); c.fillText('— Pareto front', m.l + 300, m.t + 12);
  }

  // ---------- exports ----------
  function download(text, fn) {
    const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([text], { type: 'text/plain' })); a.download = fn;
    document.body.appendChild(a); a.click(); a.remove();
  }
  function scala(p) {
    const [ras, btb, bht, iS, iW, iT, mdu, vm, dS, dW, dT, msh] = p;
    const btbP = btb > 0 ? `Some(BTBParams(nEntries = ${btb}, nRAS = ${ras}, bhtParams = ${bht > 0 ? `Some(BHTParams(nEntries = ${bht}))` : 'None'}))` : 'None';
    return `// CircuitPilot AI - processor proposed by the MATLAB-trained designer
// TEMPLATE: field names follow rocket-chip (RocketTileParams, BTBParams,
// ICacheParams, DCacheParams, MulDivParams). Check them against the
// rocket-chip version inside your Chipyard checkout before building.
package chipyard

import org.chipsalliance.cde.config.Config
import freechips.rocketchip.subsystem._
import freechips.rocketchip.rocket._
import freechips.rocketchip.tile._

class WithCircuitPilotRocket extends Config((site, here, up) => {
  case TilesLocated(InSubsystem) => up(TilesLocated(InSubsystem), site) map {
    case tp: RocketTileAttachParams => tp.copy(tileParams = tp.tileParams.copy(
      core   = tp.tileParams.core.copy(useVM = ${vm ? 'true' : 'false'}, mulDiv = Some(MulDivParams(mulUnroll = ${mdu}))),
      btb    = ${btbP},
      icache = Some(ICacheParams(nSets = ${iS}, nWays = ${iW}, nTLBWays = ${iT})),
      dcache = Some(DCacheParams(nSets = ${dS}, nWays = ${dW}, nTLBWays = ${dT}, nMSHRs = ${msh}))))
    case other => other
  }
})

class CircuitPilotRocketConfig extends Config(
  new WithCircuitPilotRocket ++
  new freechips.rocketchip.rocket.WithNHugeCores(1) ++
  new chipyard.config.AbstractConfig)
`;
  }
  function spec(L) {
    const o = {}; M.arch.forEach((a, j) => o[a] = L.best.p[j]);
    return { tool: 'CircuitPilot AI Processor Designer', models: M.tool, requirements: L.r, settings: o,
      predicted: { area_um2: Math.round(L.best.A), power_mW: +L.best.W.toFixed(3), capability_proxy: +L.best.C.toFixed(3) },
      bestReal: L.realBest ? { name: M.real.names[L.realBest.i], area_um2: L.realBest.A, power_mW: L.realBest.W } : null,
      nearestRealDistance: L.ham[0].d, status: 'predicted only - not yet built' };
  }
  function guide(L) {
    return `# Build the proposed processor: RocketChip -> RTL -> OpenROAD

Proposed by CircuitPilot AI (${M.tool} models). Predicted: ${fmt(L.best.A)} um^2, ${fmt(L.best.W, 2)} mW at ${L.r.freq} MHz.
Status: predicted only. These steps turn it into a real layout so the prediction can be checked.

## What you need
- Linux machine or cloud VM with about 40 GB free disk and 16 GB RAM (a laptop with little free space or
  free Google Colab is usually not enough for a full processor build).
- Chipyard (includes rocket-chip) and an OpenROAD flow (LibreLane / OpenROAD-flow-scripts).

## Steps
1. Install Chipyard following its documentation (this downloads the toolchains; it takes a long time).
2. Copy CircuitPilotRocketConfig.scala into generators/chipyard/src/main/scala/config/.
   It is a template: check the parameter names against your rocket-chip version.
3. Generate the RTL:  cd sims/verilator && make CONFIG=CircuitPilotRocketConfig verilog
4. Take the RocketTile module from the generated Verilog and run it through your OpenROAD flow
   at ${L.r.freq} MHz. Caches become flip-flop arrays unless you map them to SRAM macros.
5. Compare the measured area, power and WNS with the prediction above, add the run to the
   dataset and retrain in MATLAB (CircuitPilot_DesignerExport.m).

Note: the dataset's process kit is not stated in its repository, so absolute numbers from a
different process (for example SKY130) are not directly comparable; compare trends, or rebuild
a few of the original 200 configurations in the same flow first.
`;
  }

  // ---------- boot ----------
  async function boot() {
    inject();
    try {
      const r = await fetch('processor_models.json', { cache: 'no-cache' });
      if (!r.ok) throw new Error('missing');
      M = await r.json();
      M.A = prepModel(M.models.area); M.P = prepModel(M.models.power);
      M.real.P = M.real.P.map(arr);
      ['A', 'W', 'WNS'].forEach(k => M.real[k] = M.real[k].map(row => arr(row).map(v => v == null ? NaN : v)));
      M.freqs = arr(M.freqs); M.pTiming = arr(M.pTiming);
      const t = selfTest();
      $('dStatus').innerHTML = `Models: <b>${esc(M.tool)}</b>, exported ${esc(M.created)} — ${M.A.trees.length + M.P.trees.length} boosted trees. ` +
        `Self-test against MATLAB on ${t.n} designs: max difference ${t.ea.toFixed(4)}% (area), ${t.ep.toFixed(4)}% (power).`;
      fillControls(); $('dRun').disabled = false;
    } catch (e) {
      $('dStatus').innerHTML = 'Models not found. In MATLAB, run <b>CircuitPilot_DesignerExport.m</b> and upload <b>processor_models.json</b> next to index.html.';
      return;
    }
    try { const o = await fetch('processor_designs.json', { cache: 'no-cache' }); if (o.ok) { const j = await o.json(); OFFICIAL = arr(j.results); } } catch (e) { /* optional */ }
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot); else boot();
})();
