%% CircuitPilot AI - RUN EVERYTHING (MATLAB backend)
% Press Run. Each step saves its tables (.csv) and figures (.png) in this
% folder, so nothing is lost when the next step starts.
%
%   Step  Script                              Time      Outputs
%   1     CircuitPilot_Module2_RocketChip     ~1 min    m2_results.csv, m2_*.png
%   2     CircuitPilot_VexiiCheck             ~2 min    vexii_*.png
%   3     CircuitPilot_ProcessorDesigner      ~3 min    designer_results.csv, designer_*.png, processor_designs.json
%   4     CircuitPilot_Validation             ~8 min    val_*.csv, val_*.png
%   5     CircuitPilot_DesignerExport         ~1 min    processor_models.json  (for the web app)
%   6     CircuitPilot_AutoML                 ~10 min   automl_*.csv/.png      (OFF by default, see below)
%   7     CircuitPilot_FlowStudio             ~1 min    opens the Module 1 app (stays open at the end)
%
% Needs: MATLAB + Statistics and Machine Learning Toolbox (MATLAB Online works).
% Every script also runs on its own: open it and press Run.

here = fileparts(mfilename('fullpath'));
if isfile(fullfile(here, 'RocketChip_PPA_Data.csv')), cd(here); end
close all force; clc;
fprintf('CircuitPilot AI - running all steps in %s\n', pwd);

% (the scripts clear the workspace, so each step is written out in full)
fprintf('\n#### STEP 1/7  Module 2: RocketChip PPA models ####\n');
run('CircuitPilot_Module2_RocketChip.m');

fprintf('\n#### STEP 2/7  Second family: VexiiRiscv ####\n');
run('CircuitPilot_VexiiCheck.m');

fprintf('\n#### STEP 3/7  Processor Designer: new processors + blind test ####\n');
run('CircuitPilot_ProcessorDesigner.m');

fprintf('\n#### STEP 4/7  Testing and validation ####\n');
run('CircuitPilot_Validation.m');

fprintf('\n#### STEP 5/7  Export models for the web app ####\n');
run('CircuitPilot_DesignerExport.m');

fprintf('\n#### STEP 6/7  AutoML check: skipped (takes ~10 min) ####\n');
fprintf('To include it, remove the %% at the start of the next line.\n');
% run('CircuitPilot_AutoML.m');

fprintf('\n#### STEP 7/7  Module 1: Flow Studio app ####\n');
CircuitPilot_FlowStudio();

fprintf('\nALL DONE. Results are saved in this folder.\n');
fprintf('Web app: upload processor_models.json (and processor_designs.json) to GitHub next to index.html.\n');
