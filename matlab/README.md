# CircuitPilot AI – MATLAB backend

Everything the project needs, in one folder. Needs MATLAB (MATLAB Online works) and the
**Statistics and Machine Learning Toolbox**.

## Run everything

1. Put this whole folder in MATLAB Drive (or open the repo with the **Retrain in MATLAB** button in the web app).
2. Open `RUN_ALL.m` and press **Run**. About 15 minutes.
3. Every step saves its tables (`.csv`) and figures (`.png`) in this folder.

AutoML is off by default (about 10 extra minutes); remove the `%` in front of its line in `RUN_ALL.m` to include it.

## The files

| File | What it does | Outputs |
|---|---|---|
| `RUN_ALL.m` | Runs all steps in order | everything below |
| `CircuitPilot_FlowStudio.m` | **Module 1**: OpenLane pass/fail + area, power, WNS; interactive app; exports OpenLane packages and EDA Playground files | `sweep_clean.csv`, `packages/` |
| `CircuitPilot_Module2_RocketChip.m` | **Module 2**: RocketChip PPA (split by processor, naive / random forest / boosted trees / neural net) | `m2_results.csv`, `m2_*.png` |
| `CircuitPilot_VexiiCheck.m` | Second processor family (VexiiRiscv) + learning curve | `vexii_*.png` |
| `CircuitPilot_ProcessorDesigner.m` | Searches 3.46 M RocketChip configurations for 3 use cases, blind test, neighbour check | `designer_results.csv`, `designer_*.png`, `processor_designs.json` |
| `CircuitPilot_Validation.m` | 5 random splits, grouped 5-fold CV, unseen clock, pass/fail F1 + confusion matrix | `val_*.csv`, `val_*.png` |
| `CircuitPilot_AutoML.m` | `fitrauto` tries 7 model families; compares with our boosted trees | `automl_*.csv/.png/.mat` |
| `CircuitPilot_DesignerExport.m` | Exports the trained trees for the web app | `processor_models.json` |
| `CircuitPilot_spm_design.sv`, `CircuitPilot_tb_template.sv` | spm design + self-checking testbench template for EDA Playground | |
| `RocketChip_PPA_Data.csv`, `VexiiRiscv_PPA_Data.csv` | OpenPPA-Arch data (MIT licence, github.com/HKUSTGZ-MICS-LYU/OpenPPA-Arch) | |
| `sweep_results_backup.csv` | OpenLane/SKY130 sweep, 1,053 runs (spm, picorv32, ai_accel) | |

Every script also runs on its own: open it and press **Run**. Scripts move into their own folder
first, so they work wherever the folder is. Save a file before running it (an unsaved tab runs
from a temporary folder and cannot find the CSVs).

## Update the web app from MATLAB

When this folder sits inside the GitHub repository (opened with **Retrain in MATLAB**),
`CircuitPilot_DesignerExport.m` and `CircuitPilot_ProcessorDesigner.m` write
`processor_models.json` and `processor_designs.json` straight next to `index.html`.
Commit and push them with MATLAB's source control (right-click in the Files panel →
Source Control → Commit, then Push), and the site updates in a minute or two.
