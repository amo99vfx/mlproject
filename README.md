# CircuitPilot AI

**A machine-learning copilot for chip physical design.** CircuitPilot learns from real OpenLane / OpenROAD runs and predicts, in milliseconds, what a multi-hour place-and-route run will do: whether it will pass, and its area, power and timing. It then recommends the best configuration, exports a ready-to-run OpenLane package, and generates an EDA Playground testbench to simulate it.

> AIML Lab project (24ECE155) · Amogh M S · Electronics & Communication Engineering, BNM Institute of Technology, Bengaluru

**Live demo:** https://amo99vfx.github.io/mlproject/

---

## Why

Every OpenLane run (synthesis → floorplan → placement → clock tree → routing → sign-off) takes minutes to hours, and choosing the flow settings is trial and error. In the sweep used here, **709 of 1,053 runs failed**. CircuitPilot acts as a **surrogate model**: it predicts the outcome first, so tool time is spent only on configurations likely to pass.

## Features

| | |
|---|---|
| **Ask CircuitPilot** | Chat copilot: "best config for picorv32 under 70 mW", "why does it fail?", "compare all designs", "simulate it in EDA Playground" |
| **Design Studio** | Pick design + knobs → live PASS / TIMING FAIL / FLOW FAIL probabilities, area, power, WNS and a P(PASS) heatmap |
| **Recommend** | Searches all 480 knob combinations per design and ranks those predicted to pass for a chosen goal |
| **Export** | One-click OpenLane package: `config.json`, `constraints.sdc`, `prediction.json`, run script |
| **Simulate** | Generates `design.sv` + `testbench.sv` for EDA Playground with the ML prediction written in |
| **Models** | Random Forest vs Boosted Trees vs Neural Network comparison, confusion matrix, predicted-vs-actual plot |
| **Processor Designer** | Searches 3.46 M RocketChip RISC-V configurations with the MATLAB-trained boosted trees and proposes a new processor for a use case (needs `processor_models.json` from `matlab/CircuitPilot_DesignerExport.m`) |
| **Verify (real flow)** | Pick a config → ML prediction → EDA Playground files → **Yosys synthesis inside the browser** (WebAssembly) → ready-made Colab notebook for the real LibreLane/OpenROAD flow → drop the result back for predicted vs actual |
| **Validation** | AutoML vs our model, 5 random splits, grouped 5-fold CV, unseen-clock limit, pass/fail F1 and confusion matrix, designer blind test |
| **Demo guide** | 9-minute demo script, 50 examiner questions, careful things; printable |
| **Retrain in MATLAB** | Opens the `matlab/` backend in MATLAB Online in one click |
| **Installable** | Works offline and installs as an app on phone or laptop |

[![Open in MATLAB Online](https://www.mathworks.com/images/responsive/global/open-in-matlab-online.svg)](https://matlab.mathworks.com/open/github/v1?repo=amo99vfx/mlproject&file=matlab/RUN_ALL.m)
[![Open in Colab](https://colab.research.google.com/assets/colab-badge.svg)](https://colab.research.google.com/github/amo99vfx/mlproject/blob/main/colab/CircuitPilot_Flow.ipynb)

## Repository layout

| Path | Contents |
|---|---|
| `index.html`, `*.js`, `cp-modules.css` | The web app (GitHub Pages) |
| `matlab/` | Complete MATLAB backend: `RUN_ALL.m`, all scripts, data (see `matlab/README.md`) |
| `colab/CircuitPilot_Flow.ipynb` | Real LibreLane/OpenROAD flow for one configuration |
| `vendor/yosys/` | YoWASP Yosys (ISC licence) compiled to WebAssembly, for in-browser synthesis |
| `validation.json`, `processor_designs.json`, `assets/` | Results exported from MATLAB |

## How it works

```
OpenLane sweep CSV ─► MATLAB preprocessing ─► train & compare 3 models ─► predict all 984 configs
                                                                                   │
        retrain ◄── add real result ◄── run OpenROAD ◄── export package ◄── web app (Copilot · Studio)
```

All machine learning runs in **MATLAB** (Statistics and Machine Learning Toolbox). MATLAB then writes a self-contained web page holding every prediction, so the app needs no server.

## Data

**Module 1 – Physical design (OpenLane, SkyWater SKY130 130 nm)**
- 3 designs: `spm` (serial-parallel multiplier), `picorv32` (32-bit RISC-V CPU), `ai_accel` (CNN MAC accelerator)
- 4 knobs: clock period 4–10 ns, core utilisation 35–55 %, placement density 0.4–0.6, synthesis strategy 0–3
- Preprocessing: 1,053 raw rows → **896 clean runs** (N/A and −1 placeholders → missing, 72 duplicates and 85 empty runs removed, power converted to mW, outcome labelled PASS / TIMING_FAIL / FLOW_FAIL)

**Module 2 – Processor architecture (RocketChip RISC-V, [OpenPPA-Arch](https://github.com/HKUSTGZ-MICS-LYU/OpenPPA-Arch), MIT licence)**
- 200 designs × 4 clock frequencies; 12 architecture knobs (cache sets/ways, branch predictors, TLBs, mul/div unroll, virtual memory, MSHRs) + frequency
- Split **by design**: 150 processors for training, 50 never seen for testing

## Results

**Module 1 – OpenLane outcome & PPA** (25 % hold-out, MATLAB R2026b)

| Target | Random Forest | Boosted Trees | Neural Network |
|---|---|---|---|
| PASS/FAIL accuracy | 97.3 % | **98.2 %** | 95.5 % |
| Core area error (MAPE) | 1.09 % | **0.51 %** | 0.76 % |
| Total power error (MAPE) | 1.88 % | **0.54 %** | 1.66 % |
| WNS error (MAE) | 0.047 ns | **0.002 ns** | 0.024 ns |

Deployed: Boosted Trees for area, power and WNS; Random Forest for the outcome (it gives true probabilities).

**Module 2 – RocketChip architecture → PPA** (50 unseen processors)

| Model | Area MAPE | Power MAPE | Power R² within freq. | WNS MAE | WNS R² within freq. |
|---|---|---|---|---|---|
| Naive (frequency average) | 23.4 % | 24.3 % | −0.03 | 0.034 ns | −0.01 |
| Random Forest | 4.80 % | 6.38 % | 0.88 | **0.029 ns** | **0.15** |
| Boosted Trees | **3.11 %** | **2.77 %** | **0.98** | 0.030 ns | −0.07 |
| Neural Network | 4.23 % | 8.47 % | 0.72 | 0.062 ns | −3.35 |

Key findings:
- Cache ways (`nICacheWays`, `nDCacheWays`) are the biggest drivers of chip area.
- **The WNS trap:** every model scores R² ≈ 0.999 on timing only because the clock frequency dominates it; within one frequency the best model explains just 15 %. Architecture knobs alone cannot predict slack.

**Simulation:** the generated testbench for `spm` at the predicted 250 MHz passes 1,018 / 1,018 checks (Icarus Verilog 12, EDA Playground).

## Run it yourself

### 1. Train and build (MATLAB R2021a+ with Statistics and Machine Learning Toolbox)
Put these in one folder: `CircuitPilot_FlowStudio.m`, `CircuitPilot_web_template.html`, `CircuitPilot_spm_design.sv`, `CircuitPilot_tb_template.sv`, `webapp_assets/`, `sweep_results_backup.csv`.

```matlab
CircuitPilot_FlowStudio('sweep_results_backup.csv', 'web')   % trains + writes webapp/index.html
CircuitPilot_FlowStudio                                       % desktop app instead
ppa                                                            % Module 2: RocketChip lesson
```

### 2. Simulate in EDA Playground
1. In the app: *"Simulate the fastest spm config in EDA Playground"*, or **Simulate in EDA Playground** in Design Studio
2. On [edaplayground.com](https://www.edaplayground.com): `testbench.sv` left, `design.sv` right
3. Tools & Simulators: **Icarus Verilog 12**, tick **Open EPWave after run**, press **Run**

### 3. Deploy
Upload the **contents** of `webapp/` (not the zip, not the folder) to the root of this repository, together with an empty file named `.nojekyll`. Then go to **Settings → Pages → Deploy from a branch → main / (root) → Save**. The app goes live at `https://<user>.github.io/<repo>/` within a few minutes. (Vercel also works: Import the repo, Framework preset **Other**, Deploy.)

## Repository layout

```
index.html              the web app (built by MATLAB, all predictions embedded)
circuitpilot_web.json   the same predictions and metrics as raw data
manifest.json, sw.js    installable app + offline support
icon-192.png, icon-512.png
```

## Limitations

- Reliable only inside the swept knob ranges; a brand-new RTL design needs a small sweep first.
- `ai_accel` has no passing run in the data (only 4 ns was tried), so no safe configuration can be recommended.
- RTL simulation checks function, not timing; area, power and WNS must be confirmed by running the exported package through OpenROAD.
- The copilot's language understanding is rule-based (no external LLM); every number comes from the trained models.

## Next steps

- Train on the complete sweep (3 designs × 480 combinations), especially more ai_accel runs
- Close the loop: run recommended configs in OpenROAD, add results, retrain (active learning)
- Chain both modules: architecture choice → physical-design settings

## Tech

MATLAB (`fitcensemble`, `fitrensemble`, `fitcnet`, `fitrnet`) · HTML / JavaScript · OpenLane / OpenROAD · SkyWater SKY130 · Icarus Verilog · EDA Playground · GitHub Pages
