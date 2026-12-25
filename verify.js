/* CircuitPilot AI - Verify tab
   Pick a configuration -> ML prediction -> simulate (EDA Playground files) ->
   synthesise in the browser (Yosys compiled to WebAssembly) -> run the real
   LibreLane/OpenROAD flow in Colab -> drop the result file back to compare
   predicted against actual. */
(function () {
  'use strict';
  const $ = id => document.getElementById(id);
  const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
  const arr = x => Array.isArray(x) ? x : (x == null ? [] : [x]);
  const num = x => (x === null || x === undefined || x === '') ? NaN : Number(x);
  const fx = (x, d) => isNaN(num(x)) ? '–' : (Math.abs(num(x)) < 0.5 * Math.pow(10, -d) ? 0 : num(x)).toLocaleString('en-US', { minimumFractionDigits: d, maximumFractionDigits: d });
  const REPO = (window.CPShell && CPShell.repo) || 'amo99vfx/mlproject';
  const COLAB = 'https://colab.research.google.com/github/' + REPO + '/blob/main/colab/CircuitPilot_Flow.ipynb';
  const OUT = { PASS: ['PASS', 'ok'], TIMING_FAIL: ['TIMING FAIL', 'mid'], FLOW_FAIL: ['FLOW FAIL', 'bad'] };
  let D = null, EDA = null, cur = null, yosys = null;

  function save(name, text, type) {
    const a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob([text], { type: type || 'text/plain' }));
    a.download = name; document.body.appendChild(a); a.click();
    setTimeout(() => { URL.revokeObjectURL(a.href); a.remove(); }, 500);
  }

  function rowsOf(d) {
    const g = d.grid, n = arr(g.c).length, out = [];
    for (let i = 0; i < n; i++) out.push({ c: arr(g.c)[i], u: arr(g.u)[i], d: arr(g.d)[i], s: arr(g.s)[i],
      pp: arr(g.pp)[i], pt: arr(g.pt)[i], pf: arr(g.pf)[i], area: arr(g.area)[i], pow: arr(g.pow)[i], wns: arr(g.wns)[i],
      mo: arr(g.mo)[i], ma: arr(g.ma)[i], mp: arr(g.mp)[i], mw: arr(g.mw)[i] });
    return out;
  }
  const opt = (vals, f, sel) => vals.map(v => `<option value="${v}"${v == sel ? ' selected' : ''}>${f(v)}</option>`).join('');

  function current() {
    const d = D.find(x => x.name === $('vDes').value);
    const c = +$('vClk').value, u = +$('vUtil').value, dn = +$('vDen').value, s = +$('vStr').value;
    const r = rowsOf(d).find(r => Math.abs(r.c - c) < 1e-6 && r.u === u && Math.abs(r.d - dn) < 1e-6 && r.s === s);
    const probs = { PASS: r.pp, TIMING_FAIL: r.pt, FLOW_FAIL: r.pf };
    const verdict = Object.keys(probs).reduce((a, b) => probs[a] >= probs[b] ? a : b);
    return { design: d.name, c, u, dn, s, r, verdict };
  }

  function fillSelects(name, keep) {
    const d = D.find(x => x.name === name);
    const pass = rowsOf(d).find(r => r.mo === 'PASS');
    const pickv = (k, vals) => keep && vals.some(v => v == keep[k]) ? keep[k] : (pass ? pass[k] : vals[0]);
    $('vClk').innerHTML = opt(arr(d.clocks), v => `${(+v).toFixed(1)} ns (${Math.round(1000 / v)} MHz)`, pickv('c', arr(d.clocks)));
    $('vUtil').innerHTML = opt(arr(d.utils), v => v + ' %', pickv('u', arr(d.utils)));
    $('vDen').innerHTML = opt(arr(d.dens), v => (+v).toFixed(1), pickv('d', arr(d.dens)));
    $('vStr').innerHTML = opt(arr(d.strats), v => 'AREA ' + v, pickv('s', arr(d.strats)));
  }

  function showPred() {
    cur = current();
    const r = cur.r, o = OUT[cur.verdict];
    const pmax = Math.max(r.pp, r.pt, r.pf);
    const meas = r.mo ? `<p class="cpnote">This exact run is in the training sweep (OpenLane v1): measured <b>${esc(r.mo.replace('_', ' '))}</b>, area ${fx(r.ma, 0)} µm², power ${fx(r.mp, 3)} mW, WNS ${fx(r.mw, 3)} ns.</p>`
                      : `<p class="cpnote">This configuration was <b>never run</b> in the sweep, so this is a pure ML prediction. That makes it the most convincing one to verify.</p>`;
    $('vPred').innerHTML = `
      <div class="cpk">
        <div><b><span class="cptag ${o[1]}" style="font-size:15px">${o[0]}</span></b><span>predicted outcome, ${Math.round(100 * pmax)} % confident</span></div>
        <div><b>${fx(r.area, 0)}</b><span>core area (µm²)</span></div>
        <div><b>${cur.verdict === 'FLOW_FAIL' ? '–' : fx(r.pow, 3)}</b><span>power (mW)</span></div>
        <div><b>${cur.verdict === 'FLOW_FAIL' ? '–' : (r.wns >= 0 ? '+' : '') + fx(r.wns, 3)}</b><span>WNS (ns), ≥ 0 meets timing</span></div>
      </div>${meas}`;
    const sim = cur.design === 'spm';
    $('vSimBox').style.opacity = sim ? 1 : .45;
    $('vSimNote').textContent = sim ? '' : 'The simulation testbench and in-browser synthesis are prepared for spm. picorv32 is verified with the full flow (step 4).';
    $('vColabCfg').textContent = `DESIGN = "${cur.design}"   CLOCK_PERIOD = ${cur.c}   FP_CORE_UTIL = ${cur.u}   DENSITY = ${cur.dn}   SYNTH_STRATEGY = ${cur.s}`;
    $('vLong').hidden = cur.design !== 'picorv32';
  }

  // ---------- step 2: EDA Playground files ----------
  function edaFiles() {
    const r = cur.r, names = { PASS: 'PASS', TIMING_FAIL: 'TIMING FAIL', FLOW_FAIL: 'FLOW FAIL' };
    const v = { GEN: new Date().toISOString().slice(0, 16).replace('T', ' '), SOURCE: r.mo ? 'also measured in the sweep: ' + r.mo : 'pure ML prediction - never run in the sweep',
      DESIGN: cur.design, CLK_NS: cur.c.toFixed(2), FREQ: Math.round(1000 / cur.c), UTIL: cur.u, DENS: cur.dn.toFixed(1), STRAT: cur.s,
      VERDICT: names[cur.verdict], P_PASS: Math.round(100 * r.pp), AREA: Math.round(r.area), POWER: (+r.pow).toFixed(3), WNS: (+r.wns).toFixed(3),
      ML_PASS: cur.verdict === 'PASS' ? 1 : 0 };
    let tb = EDA.tb; Object.keys(v).forEach(k => { tb = tb.split('{{' + k + '}}').join(String(v[k])); });
    return { design: EDA.design, tb };
  }

  // ---------- step 3: Yosys in the browser ----------
  async function synth() {
    const btn = $('vSynth'), out = $('vSynOut'), bar = $('vSynBar');
    btn.disabled = true; out.textContent = 'Loading Yosys (WebAssembly, about 80 MB the first time; it is cached afterwards)…';
    try {
      if (!yosys) yosys = await import(new URL('vendor/yosys/bundle.js', location.href).href);
      const src = await (await fetch('assets/spm_openlane.v')).text();
      let log = '';
      const t0 = performance.now();
      const files = await yosys.runYosys(['-q', '-p', 'read_verilog spm.v; synth -top spm -flatten; tee -o stat.txt stat'], { 'spm.v': src }, {
        stdout: b => { if (b) log += new TextDecoder().decode(b); }, stderr: b => { if (b) log += new TextDecoder().decode(b); },
        fetchProgress: e => { bar.style.width = Math.round(100 * e.doneLength / Math.max(1, e.totalLength)) + '%'; out.textContent = `Downloading Yosys… ${Math.round(100 * e.doneLength / Math.max(1, e.totalLength))} %`; } });
      const ms = performance.now() - t0; bar.style.width = '100%';
      const stat = typeof files['stat.txt'] === 'string' ? files['stat.txt'] : new TextDecoder().decode(files['stat.txt']);
      const cells = {}; let total = 0;
      stat.split('\n').forEach(l => { const m = l.match(/^\s+(\d+)\s+\$_(\w+?)_?\s*$/); if (m) { cells[m[2]] = +m[1]; total += +m[1]; } });
      const ff = Object.keys(cells).filter(k => /DFF/.test(k)).reduce((a, k) => a + cells[k], 0);
      $('vSynRes').innerHTML = `<div class="cpk" style="margin-top:12px">
          <div><b>${total}</b><span>logic cells after synthesis</span></div>
          <div><b>${ff}</b><span>flip-flops (registers)</span></div>
          <div><b>${total - ff}</b><span>gates (AND / NAND / XOR …)</span></div>
          <div><b>${(ms / 1000).toFixed(1)} s</b><span>synthesis time in this browser</span></div></div>
        <p class="cpnote">Real Yosys, the same synthesis tool LibreLane uses, running inside the browser. These are generic gates;
        the full flow maps them onto SKY130 standard cells, adds buffers and the clock tree, so its cell count is higher.</p>`;
      out.textContent = stat.trim();
    } catch (e) {
      out.textContent = 'Yosys could not run here: ' + e.message + (location.protocol === 'file:' ? '\n(Open the app from its https address, not as a local file.)' : '');
    } finally { btn.disabled = false; }
  }

  // ---------- step 4: Colab notebook ----------
  async function notebook() {
    const r = await fetch('colab/CircuitPilot_Flow.ipynb'); const nb = await r.json();
    const p = cur.r, set = (src, k, v) => src.replace(new RegExp('^' + k + ' = .*?(  # @param.*)?$', 'm'), (m, tail) => k + ' = ' + v + (tail || ''));
    nb.cells.forEach(c => {
      if (c.cell_type !== 'code') return;
      let s = c.source.join('');
      if (s.indexOf('CircuitPilot configuration') < 0) return;
      s = set(s, 'DESIGN', JSON.stringify(cur.design)); s = set(s, 'CLOCK_PERIOD', cur.c); s = set(s, 'FP_CORE_UTIL', cur.u);
      s = set(s, 'DENSITY', cur.dn); s = set(s, 'SYNTH_STRATEGY', cur.s);
      s = set(s, 'PRED_OUTCOME', JSON.stringify(cur.verdict)); s = set(s, 'PRED_AREA_UM2', JSON.stringify(String(Math.round(p.area))));
      s = set(s, 'PRED_POWER_MW', JSON.stringify((+p.pow).toFixed(4))); s = set(s, 'PRED_WNS_NS', JSON.stringify((+p.wns).toFixed(4)));
      c.source = s.split(/(?<=\n)/);
    });
    save(`CircuitPilot_${cur.design}_c${Math.round(cur.c * 10)}_u${cur.u}_d${Math.round(cur.dn * 10)}_s${cur.s}.ipynb`, JSON.stringify(nb, null, 1), 'application/json');
  }

  // ---------- step 5: compare ----------
  function compare(res) {
    const d = D.find(x => x.name === res.design) || D.find(x => x.name === cur.design);
    const r = rowsOf(d).find(r => Math.abs(r.c - num(res.clock_period_ns)) < 1e-6 && r.u === num(res.core_util) &&
      Math.abs(r.d - num(res.density)) < 1e-6 && r.s === num(res.synth_strategy));
    if (!r) { $('vCmp').innerHTML = '<p class="cpnote">This result is for a configuration outside the model grid.</p>'; return; }
    const probs = { PASS: r.pp, TIMING_FAIL: r.pt, FLOW_FAIL: r.pf };
    const pv = Object.keys(probs).reduce((a, b) => probs[a] >= probs[b] ? a : b);
    const okO = (pv === 'PASS') === (res.outcome === 'PASS');
    const err = (p, a) => isNaN(num(p)) || isNaN(num(a)) || !num(a) ? '–' : (100 * (num(p) - num(a)) / num(a)).toFixed(1) + ' %';
    $('vCmp').innerHTML = `<div class="cpscroll"><table class="cpt" style="margin-top:12px">
      <tr><th>${esc(res.design)} · ${num(res.clock_period_ns)} ns · util ${res.core_util} % · density ${res.density} · AREA ${res.synth_strategy}</th><th class="n">CircuitPilot (ML)</th><th class="n">Real flow (${esc(res.tool || 'LibreLane')})</th><th class="n">Difference</th></tr>
      <tr><td>Outcome</td><td class="n">${OUT[pv][0]}</td><td class="n">${esc(String(res.outcome).replace('_', ' '))}</td><td class="n"><span class="cptag ${okO ? 'ok' : 'bad'}">${okO ? 'match' : 'mismatch'}</span></td></tr>
      <tr><td>Core area (µm²)</td><td class="n">${fx(r.area, 0)}</td><td class="n">${fx(res.core_area_um2, 0)}</td><td class="n">${err(r.area, res.core_area_um2)}</td></tr>
      <tr><td>WNS (ns)</td><td class="n">${fx(r.wns, 3)}</td><td class="n">${fx(res.wns_ns, 3)}</td><td class="n">${isNaN(num(res.wns_ns)) ? '–' : (num(r.wns) - num(res.wns_ns)).toFixed(3) + ' ns'}</td></tr>
      <tr><td>Power (mW)</td><td class="n">${fx(r.pow, 3)}</td><td class="n">${fx(res.power_mW, 3)}</td><td class="n">${err(r.pow, res.power_mW)}</td></tr>
      <tr><td>Flow run time</td><td class="n">milliseconds</td><td class="n">${fx(res.flow_minutes, 1)} min</td><td class="n"></td></tr>
    </table></div>
    <div class="cpwarn">The model was trained on OpenLane v1 runs; Colab uses the newer LibreLane. Pass/fail, timing and area carry over,
    but absolute power does not: the two tool versions report power with different analysis settings. Compare power only between runs made with the same tool.</div>`;
  }

  function build(sec) {
    sec.innerHTML = `
    <div class="cpwrap">
      <div class="card cphero"><h2>Verify a prediction with the real tools</h2>
        <p>Pick any configuration. CircuitPilot predicts it in milliseconds; then check it step by step with the same tools a chip team uses:
        simulation, synthesis and the full OpenROAD place-and-route flow.</p></div>

      <div class="card cpstep"><div class="num">1</div><div style="flex:1">
        <h3>Choose a configuration</h3>
        <div class="cpform">
          <div><label>Design</label><select id="vDes">${D.map(d => `<option${d.name === 'spm' ? ' selected' : ''}>${esc(d.name)}</option>`).join('')}</select></div>
          <div><label>Clock period</label><select id="vClk"></select></div>
          <div><label>Core utilisation</label><select id="vUtil"></select></div>
          <div><label>Placement density</label><select id="vDen"></select></div>
          <div><label>Synthesis strategy</label><select id="vStr"></select></div>
        </div>
        <div id="vPred" style="margin-top:14px"></div></div></div>

      <div class="card cpstep" id="vSimBox"><div class="num">2</div><div style="flex:1">
        <h3>Simulate (does the circuit work?)</h3>
        <p class="cpnote" style="margin-top:0">Downloads <b>design.sv</b> and a self-checking <b>testbench.sv</b> with this prediction written into it.
        In EDA Playground choose <b>Icarus Verilog 12</b>, tick <b>Open EPWave after run</b>, paste both files and press Run.</p>
        <div class="cpbtns"><button class="btn primary" id="vEda">Download design.sv + testbench.sv</button>
          <a class="btn ghost" href="https://www.edaplayground.com/" target="_blank" rel="noopener">Open EDA Playground</a></div>
        <p class="cpnote" id="vSimNote"></p></div></div>

      <div class="card cpstep"><div class="num">3</div><div style="flex:1">
        <h3>Synthesise in this browser</h3>
        <p class="cpnote" style="margin-top:0">Runs the real Yosys synthesis tool, compiled to WebAssembly, on the spm Verilog: no server, no install.</p>
        <div class="cpbtns"><button class="btn primary" id="vSynth">Run Yosys synthesis</button></div>
        <div class="cpprog"><i id="vSynBar"></i></div><div id="vSynRes"></div>
        <pre class="cpmono" id="vSynOut">Not run yet.</pre></div></div>

      <div class="card cpstep"><div class="num">4</div><div style="flex:1">
        <h3>Run the real flow (LibreLane / OpenROAD on Google Colab)</h3>
        <p class="cpnote" style="margin-top:0">Download the notebook prepared for this configuration and open it in Colab (File → Upload notebook),
        or open the shared notebook and type these values into its form. Then <b>Runtime → Run all</b>. Installing takes 5–10 minutes; spm then runs in a few minutes.</p>
        <pre class="cpmono" id="vColabCfg"></pre>
        <p class="cpnote" id="vLong" hidden><b>picorv32</b> is a full RISC-V CPU: the run takes well over 30 minutes, so run it before the demo.</p>
        <div class="cpbtns"><button class="btn primary" id="vNb">Download notebook for this config</button>
          <a class="btn ghost" href="${COLAB}" target="_blank" rel="noopener">Open shared notebook in Colab</a></div></div></div>

      <div class="card cpstep"><div class="num">5</div><div style="flex:1">
        <h3>Compare predicted vs actual</h3>
        <div class="cpdrop" id="vDrop">Drop <b>circuitpilot_result.json</b> here (downloaded by the notebook), or click to choose it.
          <input type="file" id="vFile" accept=".json" hidden></div>
        <div id="vCmp"></div></div></div>
    </div>`;
    const re = () => showPred();
    $('vDes').onchange = () => { fillSelects($('vDes').value); re(); };
    ['vClk', 'vUtil', 'vDen', 'vStr'].forEach(id => $(id).onchange = re);
    fillSelects('spm'); showPred();
    $('vEda').onclick = () => { if (cur.design !== 'spm' || !EDA) return; const f = edaFiles(); save('design.sv', f.design); setTimeout(() => save('testbench.sv', f.tb), 400); };
    $('vSynth').onclick = synth;
    $('vNb').onclick = () => notebook().catch(e => alert('Could not build the notebook: ' + e.message));
    const drop = $('vDrop'), fi = $('vFile');
    const read = f => f.text().then(t => compare(JSON.parse(t))).catch(e => { $('vCmp').innerHTML = '<p class="cpnote">Could not read that file: ' + esc(e.message) + '</p>'; });
    drop.onclick = () => fi.click(); fi.onchange = () => fi.files[0] && read(fi.files[0]);
    drop.ondragover = e => { e.preventDefault(); drop.classList.add('over'); };
    drop.ondragleave = () => drop.classList.remove('over');
    drop.ondrop = e => { e.preventDefault(); drop.classList.remove('over'); if (e.dataTransfer.files[0]) read(e.dataTransfer.files[0]); };
  }

  async function init() {
    if (!window.CPShell) return;
    const sec = CPShell.addTab('verify', 'Verify (real flow)', 'models');
    if (!sec) return;
    sec.innerHTML = '<div class="card">Loading…</div>';
    try {
      const j = await (await fetch('circuitpilot_web.json', { cache: 'no-cache' })).json();
      D = arr(j.designs).filter(d => d.name !== 'ai_accel'); EDA = j.eda && j.eda.design ? j.eda : null;
      build(sec);
    } catch (e) { sec.innerHTML = '<div class="card">circuitpilot_web.json could not be loaded: ' + esc(e.message) + '</div>'; }
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init); else init();
})();
