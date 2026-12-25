/* CircuitPilot AI - Demo guide tab: demo script, examiner Q&A, careful things. Printable. */
(function () {
  'use strict';
  const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

  const SCRIPT = [
    ['0:00', 'The problem', 'Before a chip is made, every design choice (cache size, clock, flow settings) changes its power, performance and area. The only way to know them is the full chip flow, which takes a long time per design, and there are millions of possible designs. CircuitPilot learns from chips that were already built and predicts PPA in milliseconds.'],
    ['0:40', 'The data', 'Module 1: 1,053 real OpenLane runs on SKY130 (spm, picorv32, ai_accel) with different flow settings. Module 2: 200 RocketChip RISC-V processors taken through a full back-end flow at four clocks (OpenPPA-Arch, MIT licence), plus 199 VexiiRiscv processors as a second family.'],
    ['1:20', 'MATLAB: Module 1 live', 'Run CircuitPilot_FlowStudio. Change clock and utilisation and watch P(PASS), area, power and WNS update. Click "Recommend best config", then "Export OpenLane package".'],
    ['2:30', 'MATLAB: Module 2 results', 'Show the split by processor, the naive baseline and the results table: boosted trees predict area and power of unseen processors within about 3 %.'],
    ['3:30', 'MATLAB: validation', 'AutoML chart (our model beat 7 model families on all 4 targets), 5 random splits (3.2 ± 0.3 %), grouped cross-validation, the unseen-clock limit and the F1 for picorv32.'],
    ['4:45', 'Web app: Processor Designer', 'Same MATLAB-trained trees running in the browser (self-test: 0 difference). Pick "Linux edge", press Design: about 260,000 new processors searched in seconds; the proposal uses 9.1 % less power than the best real one, with a 1.5 % blind-test error.'],
    ['6:00', 'Real tools: Verify tab', 'Pick an spm configuration, show the prediction, run Yosys synthesis inside the browser, show the EDA Playground simulation and the OpenROAD result from Colab next to the prediction.'],
    ['7:30', 'Limits (say them yourself)', 'VexiiRiscv needs more data (about 35 % error). Trees cannot extrapolate to an unseen clock. Absolute power does not transfer between tool versions. A new RTL design needs a small sweep before the model covers it.'],
    ['8:15', 'Close', 'Chip flows are slow and the design space is huge. CircuitPilot learns from past runs, predicts PPA in milliseconds and was validated honestly on data it never saw. MATLAB trains and validates; the web app deploys the same models.']
  ];

  const QA = [
    ['Basics', [
      ['What problem does CircuitPilot solve?', 'Finding out a chip\'s power, performance and area normally needs the full physical-design flow for every design. CircuitPilot learns from flows that were already run and predicts those results in milliseconds, so many more designs can be explored before anything is built.'],
      ['What is PPA?', 'Power (energy used), Performance (whether the chip meets its clock, measured here by WNS) and Area (silicon size, which sets the cost).'],
      ['What is WNS?', 'Worst negative slack: the timing margin of the slowest path. WNS ≥ 0 means the chip meets its clock; WNS < 0 means some path is too slow.'],
      ['What are utilisation and placement density?', 'Core utilisation is the share of the core area filled by cells; placement density is how tightly the placer packs them. High utilisation with low density makes placement crash, which the data shows.'],
      ['Why is the chip flow slow?', 'Synthesis, placement, clock-tree synthesis, routing and sign-off each solve large optimisation problems over thousands to millions of cells and wires. Even the small picorv32 needed about half an hour just to reach routing in Colab.'],
      ['What does "surrogate model" mean here?', 'A fast model that imitates a slow tool: it learns the mapping from settings to results and answers instantly instead of running the tool.'],
      ['What are spm, picorv32 and ai_accel?', 'spm is a 32-bit serial-parallel multiplier (the classic OpenLane example), picorv32 is a small open-source RISC-V CPU, and ai_accel is an accelerator design that was only tried at 4 ns and never passed.'],
      ['What are the stages of the chip flow?', 'Synthesis (Verilog to gates), floorplan, tap/endcap cells, I/O pins, power grid, global and detailed placement, clock-tree synthesis, routing, parasitic extraction, static timing analysis, DRC/LVS checks and finally the GDS layout.']
    ]],
    ['Data', [
      ['Where does the data come from?', 'Module 1: an OpenLane parameter sweep on SKY130 (1,053 runs of spm, picorv32 and ai_accel). Module 2: OpenPPA-Arch (MIT licence), 200 RocketChip and 199 VexiiRiscv processors with measured post-layout area, power and timing.'],
      ['How did you clean the data?', 'N/A values were read as missing, duplicate run tags were removed (keeping the most complete copy), runs with no floorplan were dropped, -1 placeholders became missing, and power columns were summed into mW. Failed back-end runs with missing labels were removed in Module 2.'],
      ['Why log scale for power and frequency?', 'Power spans about 1 to 70 mW and frequency 100 to 4,000 MHz. On a log scale the errors are relative, which matches how engineers think about power.'],
      ['How big is the design space?', 'For RocketChip, every combination of the 12 setting values seen in the data gives 3,456,000 processors. Only 200 were built.'],
      ['Is 200 processors enough?', 'For RocketChip, yes: the error is about 3 % and stable across splits. For VexiiRiscv (37 settings) it is not: the learning curve keeps falling, so more data would help.'],
      ['What are the 12 RocketChip settings?', 'Instruction and data cache sets and ways, instruction and data TLB ways, branch target buffer, branch history table and return-address stack sizes, multiply/divide unroll, virtual memory on/off and the number of MSHRs (outstanding cache misses).'],
      ['Why remove duplicate runs?', 'The same configuration appeared more than once. Keeping both copies would count one run twice and could leak it into both training and testing.']
    ]],
    ['Models', [
      ['Which models did you use?', 'A naive baseline, random forest, gradient-boosted trees (LSBoost) and a neural network, all in MATLAB\'s Statistics and Machine Learning Toolbox. Boosted trees were best for area and power.'],
      ['How do boosted trees work?', 'They add small decision trees one after another; each new tree is fitted to the errors the previous trees still make. 300 trees with learning rate 0.1 and up to 20 splits each.'],
      ['Why not deep learning?', 'The data is a small table, not images. Studies on tabular data find tree ensembles match or beat neural networks at this size, and AutoML confirmed it on our data.'],
      ['What did AutoML do?', 'MATLAB\'s fitrauto tried trees, ensembles, Gaussian process, SVM, kernel, linear and neural-net models with Bayesian tuning, only on training processors, with validation grouped by processor. Our boosted trees still won all four targets on the unseen processors.'],
      ['Why did AutoML return an SVM or GP and not the best net it saw?', 'fitrauto returns the model its optimiser estimates to be best, not the single luckiest validation score, to avoid overfitting the validation folds.'],
      ['Why is the naive baseline important?', 'It shows how much a model learns beyond the obvious. Knowing only the clock already explains most of the power, so beating the naive model is the real test.'],
      ['What is the "R² trap"?', 'For WNS every model, even the naive one, reached R² ≈ 1 because the clock decides almost all of it. The within-clock R² removes the clock effect and shows the models learned little from the architecture, so timing is reported as the share of real chips that meet timing instead.'],
      ['Why does the random forest use all inputs at every split?', 'By default each split samples about a third of the inputs. A few settings dominate area and power, so letting every split see all of them gave better results.'],
      ['Why not simple linear regression?', 'Area and power change in steps with discrete settings such as cache ways. In AutoML\'s own search the linear models were far worse than trees, nets and SVMs for that reason.'],
      ['How did you avoid overfitting?', 'Testing only on unseen processors, repeating with 5 different splits, grouped cross-validation, a learning rate of 0.1 with small trees, and tuning AutoML only on training data.']
    ]],
    ['Validation', [
      ['How do you know it works on new processors?', 'The split is by processor: all layouts of a processor are either in training or in testing, never both. 50 processors are always unseen.'],
      ['Why split by processor and not by row?', 'Each processor appears at four clocks. A random row split would put the same processor in training and testing, so the model would recognise it and the score would be inflated.'],
      ['Could your result be a lucky split?', 'No. Over 5 random splits RocketChip area is 3.22 ± 0.29 % and power 2.87 ± 0.28 %, and grouped 5-fold cross-validation, where every processor is tested once, gives 3.0 % and 2.8 %.'],
      ['What is MAPE?', 'Mean absolute percentage error: the average size of the error as a percentage of the true value.'],
      ['Why report F1 and not only accuracy?', 'picorv32 passes in only 56 of 394 runs, so a model that always says FAIL is 86 % accurate but useless. F1 for PASS (84.9 %) measures whether passing runs are actually found.'],
      ['What is the blind test in the designer?', 'The best real processors of each profile are removed from training, the model is retrained and asked to predict them. The error shows how far a proposal can be trusted: 1.5 % power error for the Linux edge profile.'],
      ['What happens at a clock you never trained on?', 'Area still works (1.4 %), but power fails (65 %) because trees cannot extrapolate. Scaling the 1,600 MHz prediction with frequency, as dynamic power does, brings it to 13 %.'],
      ['What is cross-validation?', 'The data is split into 5 parts; each part is used once for testing while the other 4 train the model. Every processor is tested exactly once, and the 5 scores show how much the result varies.'],
      ['What does the confusion matrix show?', 'For pass/fail: 333 passing runs correctly predicted, 11 passing runs predicted as fail, 5 failing runs predicted as pass, 546 failing runs correctly predicted: 16 mistakes in 895 runs.']
    ]],
    ['Processor designer', [
      ['How does the designer find a new processor?', 'It filters the 3.46 million candidates by the profile\'s requirements, predicts area and power for each, scores them by the goal and excludes the 200 real ones, so the result is genuinely new.'],
      ['Is the new processor really better?', 'For the Linux edge profile the predicted power saving (9.1 %) is about six times the blind-test power error (1.5 %), so yes for power. For the IoT node the saving (5 %) is smaller than the error (11.6 %), so it is not claimed.'],
      ['Did you build the new processor?', 'No. Building a RocketChip needs Chipyard and a long back-end run. The app exports the configuration and a build guide; the blind test and neighbour check show how far the prediction can be trusted.'],
      ['Why is timing not predicted for new processors?', 'The timing model learned almost nothing beyond the clock (the R² trap). Instead the share of real processors meeting timing at that clock is reported: 100 % at 800 MHz.']
    ]],
    ['Tools and system', [
      ['Why MATLAB?', 'The course is in MATLAB, and its Statistics and Machine Learning Toolbox covers everything used: ensembles, neural nets, AutoML, cross-validation and plotting. All training and validation is in MATLAB.'],
      ['How is MATLAB connected to the web app?', 'MATLAB trains the models and exports every tree to JSON. The web app runs those exact trees in the browser; a self-test compares the browser with MATLAB\'s own predictions (0 difference). New results come back as data and MATLAB retrains.'],
      ['Why does the chip flow run in Python/Colab?', 'LibreLane, the open-source flow around OpenROAD, is a Python tool. It produces data; all machine learning is done in MATLAB.'],
      ['What is EDA Playground used for?', 'Functional simulation of spm with a self-checking testbench: it proves the circuit multiplies correctly. RTL simulation has no gate delays, so timing is checked by OpenROAD.'],
      ['What runs inside the browser?', 'The MATLAB-trained models, the processor search, and Yosys synthesis compiled to WebAssembly. OpenROAD is too heavy for a browser, so it runs in Colab.'],
      ['What is SKY130?', 'An open-source 130 nm process design kit from SkyWater and Google, used by OpenLane and LibreLane.'],
      ['What is Yosys?', 'The open-source synthesis tool that turns Verilog into logic gates. LibreLane uses it as its first step; the web app runs it compiled to WebAssembly.'],
      ['What would a company use instead?', 'Commercial flows with ML built in, such as Synopsys DSO.ai and Cadence Cerebrus. CircuitPilot is a small, open version of the same idea.']
    ]],
    ['Limits and future work', [
      ['What are the main limitations?', 'Only 200 RocketChip processors; VexiiRiscv needs more data; models only interpolate inside the trained settings and clocks; absolute power differs between tool versions; a new RTL design needs its own small sweep.'],
      ['How would you use it on a brand-new design?', 'Run a small sweep of 20 to 30 flow runs, add them to the data, retrain in MATLAB, then let the model predict the remaining settings and confirm the recommended one with one real run.'],
      ['Why did the measured spm power differ from the prediction?', 'The training data came from OpenLane v1 and the check used LibreLane; their power reports use different analysis settings. Pass/fail, timing and area carried over; absolute power did not.'],
      ['What would you do next?', 'More processors per family, physics-aware features (for example scaling power with frequency), uncertainty estimates for each prediction, and automatic flow runs that feed results straight back into training.']
    ]]
  ];

  const CAREFUL = [
    'Never say a chip was manufactured. Say "taken from Verilog to a manufacturing-ready layout (GDS)".',
    'Quote VexiiRiscv as 37 ± 10 % (area) and 34 ± 5 % (power), not the single-split 28 %.',
    'Do not claim the IoT design is better: its saving is smaller than its blind-test error.',
    'Do not claim the model predicts any new design out of the box: a new design needs a small sweep first.',
    'Do not compare absolute power between OpenLane v1 data and a LibreLane run.',
    'Do not train live: open the MATLAB outputs that are already saved, and run only fast parts live.',
    'Keep MATLAB Online logged in and every tab open before the examiner arrives; keep the screen recording as backup.',
    'If a script errors: check the folder (all CSVs next to the script), save the file (an unsaved tab runs from a temporary folder), then run again.'
  ];

  function render(sec) {
    let n = 0;
    sec.innerHTML = `
    <div class="cpwrap">
      <div class="card cphero"><h2>Demo guide</h2>
        <p>A 9-minute demo script, ${QA.reduce((a, g) => a + g[1].length, 0)} likely examiner questions with short answers, and the things to be careful about.</p>
        <div class="cpbtns"><button class="btn primary" id="gPrint">Print / save as PDF</button><button class="btn ghost" id="gOpen">Expand all answers</button></div></div>

      <div class="card"><h2>Demo script</h2>
        <div class="cptl">${SCRIPT.map(s => `<div class="t">${s[0]}</div><div><b>${esc(s[1])}</b><p>${esc(s[2])}</p></div>`).join('')}</div></div>

      <div class="card"><h2>Examiner questions</h2>
        <input class="cpsearch" id="gSearch" placeholder="Search questions, e.g. F1, AutoML, split, power">
        ${QA.map(g => `<h3 style="margin:18px 0 6px;font-size:15px">${esc(g[0])}</h3>` + g[1].map(q => `<details class="cpq"><summary>${++n}. ${esc(q[0])}</summary><p>${esc(q[1])}</p></details>`).join('')).join('')}
      </div>

      <div class="card"><h2>Careful things</h2>
        <ul>${CAREFUL.map(c => `<li style="margin:6px 0">${esc(c)}</li>`).join('')}</ul></div>
    </div>`;
    const all = () => sec.querySelectorAll('details.cpq');
    sec.querySelector('#gOpen').onclick = e => { const open = e.target.textContent.startsWith('Expand'); all().forEach(d => d.open = open); e.target.textContent = open ? 'Collapse all answers' : 'Expand all answers'; };
    sec.querySelector('#gPrint').onclick = () => { all().forEach(d => d.open = true); sec.classList.add('print'); window.print(); setTimeout(() => sec.classList.remove('print'), 500); };
    sec.querySelector('#gSearch').oninput = e => {
      const q = e.target.value.toLowerCase().trim();
      all().forEach(d => { const hit = !q || d.textContent.toLowerCase().includes(q); d.style.display = hit ? '' : 'none'; if (q && hit) d.open = true; });
    };
  }

  function init() {
    if (!window.CPShell) return;
    const sec = CPShell.addTab('guide', 'Demo guide');
    if (sec) render(sec);
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init); else init();
})();
