/* CircuitPilot AI - Validation tab
   Shows the testing and validation results produced in MATLAB
   (CircuitPilot_AutoML.m, CircuitPilot_Validation.m, CircuitPilot_ProcessorDesigner.m).
   Numbers come from validation.json and processor_designs.json. */
(function () {
  'use strict';
  const f1 = x => x == null ? 'n/a' : Number(x).toFixed(1);
  const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

  async function load(url) { try { const r = await fetch(url, { cache: 'no-cache' }); return r.ok ? r.json() : null; } catch (_) { return null; } }

  function render(sec, V, P) {
    const a = V.automl.rows, c = V.classifier, rp = c.rows.find(r => r.design === 'picorv32'), all = c.rows[0];
    const lin = P && P.results ? P.results.find(r => r.profile === 'Linux edge device') : null;
    const wins = a.filter(r => r.gbt < r.automl && r.gbt < r.naive).length;
    sec.innerHTML = `
    <div class="cpwrap">
      <div class="card cphero">
        <h2>Testing &amp; validation</h2>
        <p>Every number on this page was produced in MATLAB on processors and runs the models <b>never saw during training</b>.
           The aim is to show how far the predictions can be trusted, and where they stop working.</p>
        <div class="cpbtns"><a class="btn primary" target="_blank" rel="noopener" href="${window.CPShell ? CPShell.matlabUrl : '#'}">Re-run in MATLAB Online</a></div>
      </div>

      <div class="cpk">
        <div><b>${esc(V.seeds[0].gbt.split(' ')[0])}%</b><span>RocketChip area error, 5 random splits of 50 unseen processors (± ${esc(V.seeds[0].gbt.split('± ')[1])})</span></div>
        <div><b>${esc(V.seeds[1].gbt.split(' ')[0])}%</b><span>RocketChip power error, same test (± ${esc(V.seeds[1].gbt.split('± ')[1])})</span></div>
        <div><b>${wins}/${a.length}</b><span>targets where our boosted trees beat AutoML's best of 7 model families</span></div>
        <div><b>${f1(rp.f1)}%</b><span>F1 for PASS on picorv32, where "always FAIL" already looks ${f1(rp.always)}% accurate</span></div>
        ${lin ? `<div><b>${lin.blindPowerErrMean.toFixed(1)}%</b><span>blind-test power error for the Linux edge processor designer (${lin.blindHidden} best real chips hidden)</span></div>` : ''}
      </div>

      <div class="card">
        <h2>1 · Did we pick the right model? (AutoML)</h2>
        <div class="cpg2">
          <div class="cpscroll"><table class="cpt">
            <tr><th>Target (50 unseen processors)</th><th class="n">Naive</th><th class="n">Boosted trees (ours)</th><th class="n">AutoML winner</th></tr>
            ${a.map(r => `<tr><td>${esc(r.target)}</td><td class="n">${f1(r.naive)}%</td><td class="n best">${f1(r.gbt)}%</td><td class="n">${f1(r.automl)}%</td></tr>`).join('')}
          </table>
          <p class="cpnote">Error = MAPE, lower is better. ${esc(V.automl.note)}</p>
          <div class="cpsay">"We let MATLAB's AutoML try trees, ensembles, Gaussian process, SVM, kernel, linear and neural-net models with Bayesian tuning. On processors it never saw, our boosted trees still won all four targets, so the model choice is backed by evidence."</div>
          </div>
          <img class="cpimg" src="assets/automl_compare.png" alt="Bar chart: naive vs boosted trees vs AutoML winner, test MAPE on 50 unseen processors per family" loading="lazy">
        </div>
      </div>

      <div class="card">
        <h2>2 · Is it stable, or one lucky split? (5 random splits)</h2>
        <div class="cpscroll"><table class="cpt">
          <tr><th>Family</th><th>Target</th><th class="n">Naive</th><th class="n">Random forest</th><th class="n">Boosted trees</th><th class="n">R² within clock</th></tr>
          ${V.seeds.map(r => `<tr><td>${esc(r.dataset)}</td><td>${esc(r.target)}</td><td class="n">${esc(r.naive)}%</td><td class="n">${esc(r.rf)}%</td><td class="n best">${esc(r.gbt)}%</td><td class="n">${esc(r.r2w)}</td></tr>`).join('')}
        </table></div>
        <p class="cpnote">Mean ± standard deviation of MAPE over seeds 1–5; each seed hides a different set of 50 processors. <b>R² within clock</b> removes the effect of the clock, so it shows what the model learned from the architecture itself.</p>
        <div class="cpwarn">VexiiRiscv (37 settings, only 199 processors) stays around 35% error with a wide spread. It is still about 3× better than the naive guess, but it needs more data. The single-split figure of 28% was a good-case split; 37 ± 10% (area) and 34 ± 5% (power) is the fair number.</div>
      </div>

      <div class="card">
        <h2>3 · Every processor tested once (grouped 5-fold cross-validation)</h2>
        <div class="cpg2">
          <div class="cpscroll"><table class="cpt">
            <tr><th>Family</th><th>Target</th><th class="n">CV error</th><th class="n">Fold range</th><th class="n">R² within clock</th></tr>
            ${V.groupcv.map(r => `<tr><td>${esc(r.dataset)}</td><td>${esc(r.target)}</td><td class="n best">${r.mape.toFixed(2)}%</td><td class="n">${esc(r.range)}%</td><td class="n">${r.r2w.toFixed(3)}</td></tr>`).join('')}
          </table>
          <p class="cpnote">All layouts of a processor are always held out together, so a processor is never in training and testing at the same time. The plot shows every prediction made on unseen data; points on the red line are perfect.</p></div>
          <img class="cpimg" src="assets/val_groupcv.png" alt="Predicted against measured area and power for every processor, grouped 5-fold cross-validation" loading="lazy">
        </div>
      </div>

      <div class="card">
        <h2>4 · Where it breaks: an unseen clock</h2>
        <div class="cpscroll"><table class="cpt">
          <tr><th>RocketChip at 4000 MHz (trained only on 100 / 800 / 1600 MHz)</th><th class="n">Error</th></tr>
          ${V.clock.map((r, i) => `<tr><td>${esc(r.what)}</td><td class="n ${i === 1 ? '' : 'best'}">${r.mape.toFixed(2)}%</td></tr>`).join('')}
        </table></div>
        <div class="cpsay">"Area doesn't depend on the clock, so it still works. Trees can't extrapolate power to a clock they never saw (65% error), but adding physics, dynamic power grows with frequency, brings it down to 13%. So we only use the pure ML model inside the trained clock range."</div>
      </div>

      <div class="card">
        <h2>5 · Module 1: will an OpenLane run pass?</h2>
        <div class="cpg1">
          <div class="cpscroll"><table class="cpt">
            <tr><th>Design</th><th class="n">Runs</th><th class="n">PASS runs</th><th class="n">"Always FAIL"</th><th class="n">Accuracy</th><th class="n">Precision</th><th class="n">Recall</th><th class="n">F1</th></tr>
            ${c.rows.map(r => `<tr${r.design === 'ALL' ? ' class="win"' : ''}><td>${esc(r.design)}</td><td class="n">${r.runs}</td><td class="n">${r.pass}</td><td class="n">${f1(r.always)}%</td><td class="n">${f1(r.acc)}%</td><td class="n">${f1(r.prec)}</td><td class="n">${f1(r.rec)}</td><td class="n best">${f1(r.f1)}</td></tr>`).join('')}
          </table>
          <p class="cpnote">Stratified 5-fold cross-validation, ROC AUC <b>${c.auc}</b>, ${c.confusion.PASS.FAIL + c.confusion.FAIL.PASS} mistakes in ${all.runs} runs.
          ai_accel never passed, so precision, recall and F1 cannot be computed for it (shown as n/a).
          These runs come from the same three designs, so this tests new <b>settings</b>, not new <b>designs</b>.</p></div>
          <img class="cpimg" src="assets/val_classifier.png" alt="Confusion matrix of the pass/fail classifier, 5-fold cross-validation" loading="lazy">
        </div>
        <div class="cpsay">"picorv32 passes only 56 of 394 times, so a model that always says FAIL looks 86% accurate but is useless. Ours reaches 96% accuracy and an F1 of 85% for PASS, which is why we report F1 and not just accuracy."</div>
      </div>

      ${P && P.results ? `<div class="card">
        <h2>6 · Processor designer: blind test</h2>
        <div class="cpscroll"><table class="cpt">
          <tr><th>Profile</th><th class="n">Best real chips hidden</th><th class="n">Area error</th><th class="n">Power error</th><th class="n">New design: area</th><th class="n">New design: power</th></tr>
          ${P.results.map(r => `<tr><td>${esc(r.profile)}</td><td class="n">${r.blindHidden}</td><td class="n">${r.blindAreaErrMean.toFixed(1)}%</td><td class="n">${r.blindPowerErrMean.toFixed(1)}%</td><td class="n">${(r.areaChangePct > 0 ? '+' : '') + r.areaChangePct.toFixed(1)}%</td><td class="n">${(r.powerChangePct > 0 ? '+' : '') + r.powerChangePct.toFixed(1)}%</td></tr>`).join('')}
        </table></div>
        <p class="cpnote">The best real processors of each profile were removed from training and then predicted. A predicted saving only counts when it is larger than this error: true for the Linux edge power saving (9.1% vs 1.5%), not for the IoT node (5.0% vs 11.6%).</p>
      </div>` : ''}

      <p class="cpnote">${esc(V.source)}.</p>
    </div>`;
  }

  async function init() {
    if (!window.CPShell) return;
    const sec = CPShell.addTab('validation', 'Validation', 'models');
    if (!sec) return;
    sec.innerHTML = '<div class="card">Loading validation results…</div>';
    const [V, P] = await Promise.all([load('validation.json'), load('processor_designs.json')]);
    if (!V) { sec.innerHTML = '<div class="card">validation.json not found next to index.html.</div>'; return; }
    render(sec, V, P);
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init); else init();
})();
