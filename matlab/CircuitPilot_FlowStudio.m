function CircuitPilot_FlowStudio(csvFile, mode)
% CIRCUITPILOT FLOW STUDIO
% ML-guided OpenLane / OpenROAD configuration picker, built on a real
% physical-design sweep (sweep_results_backup.csv: spm, picorv32, ai_accel).
%
%   1. Preprocess  : N/A -> missing, remove duplicate runs, drop empty runs,
%                    -1 sentinels -> NaN, build PASS / TIMING_FAIL / FLOW_FAIL label,
%                    total power in mW. Clean table saved as sweep_clean.csv
%   2. Train       : bagged-tree classifier  -> will this config PASS?
%                    bagged-tree regressors  -> core area, power, WNS
%   3. Design Studio: pick a design + flow knobs -> live prediction,
%                    "Recommend best" searches every knob combination,
%                    "Export package" writes config.json + SDC + run script
%
% Run:   CircuitPilot_FlowStudio            (CSV in the current folder)
%        CircuitPilot_FlowStudio('path\to\sweep_results_backup.csv')
%        CircuitPilot_FlowStudio('sweep_results_backup.csv', 'web')
%            -> trains, then builds the web app in .\webapp\index.html
%               (needs CircuitPilot_web_template.html next to this file)
% Needs: Statistics and Machine Learning Toolbox, R2021a or newer.

here = fileparts(mfilename('fullpath'));
if nargin < 1 && isfile(fullfile(here, 'sweep_results_backup.csv')), cd(here); end
if nargin < 1 || isempty(csvFile), csvFile = 'sweep_results_backup.csv'; end
if nargin < 2, mode = 'app'; end
close(findall(groot, 'Type', 'figure', 'Tag', 'CPFlowStudio'));

%% ---------- 1. PREPROCESS ----------
[T, rep] = cp_clean(csvFile);
writetable(T, 'sweep_clean.csv');
fprintf('%s\n', rep{:});

%% ---------- 2. TRAIN ----------
fprintf('\nTraining models...\n');
M = cp_train(T);
fprintf('\nDeployed models:\n');
fprintf('PASS/FAIL classifier accuracy : %.1f %%  (%s)\n', 100*M.clfAcc, M.clfName);
fprintf('Area  error (MAPE)            : %.2f %%\n', M.area.err);
fprintf('Power error (MAPE)            : %.2f %%\n', M.power.err);
fprintf('WNS   error (MAE)             : %.3f ns\n', M.wns.err);
cats = categories(T.design);

if strcmpi(mode, 'web')
    cp_build_web(T, M, rep, cats);
    return
end

%% ---------- 3. UI ----------
bg  = [0.09 0.10 0.13];  pnl = [0.14 0.15 0.19];  fld = [0.20 0.21 0.26];
fg  = [0.92 0.94 0.97];  mut = [0.60 0.65 0.72];  acc = [0.25 0.78 0.98];
okC = [0.30 0.85 0.50];  wrn = [0.98 0.75 0.30];  bad = [0.95 0.40 0.40];

fig = uifigure('Name', 'CircuitPilot Flow Studio', 'Color', bg, 'Tag', 'CPFlowStudio');
try fig.WindowState = 'maximized'; catch, fig.Position = [40 40 1400 820]; end

root = uigridlayout(fig, [2 1], 'RowHeight', {46, '1x'}, 'BackgroundColor', bg, 'Padding', [10 6 10 10]);
uilabel(root, 'Text', 'CircuitPilot  |  Flow Studio   -   ML-guided OpenLane configuration', ...
    'FontSize', 20, 'FontWeight', 'bold', 'FontColor', acc);
tg = uitabgroup(root);
t1 = uitab(tg, 'Title', '  Design Studio  ', 'BackgroundColor', bg);
t2 = uitab(tg, 'Title', '  Data & Preprocessing  ', 'BackgroundColor', bg);
t3 = uitab(tg, 'Title', '  Models  ', 'BackgroundColor', bg);

% ===== TAB 1: DESIGN STUDIO =====
g1 = uigridlayout(t1, [1 3], 'ColumnWidth', {300, '1x', '1.2x'}, 'BackgroundColor', bg);

pL = uipanel(g1, 'Title', 'Configuration', 'BackgroundColor', pnl, 'ForegroundColor', fg, 'FontWeight', 'bold');
gl = uigridlayout(pL, [17 1], 'RowHeight', repmat({'fit'}, 1, 17), 'BackgroundColor', pnl, 'Scrollable', 'on');
lab(gl, 'Design');              ddDesign = dd(gl);
lab(gl, 'Clock period');        ddClock  = dd(gl);
lab(gl, 'Core utilisation (%)'); ddUtil  = dd(gl);
lab(gl, 'Placement density');   ddDens   = dd(gl);
lab(gl, 'Synthesis strategy');  ddStrat  = dd(gl);
lab(gl, 'Optimisation goal');   ddGoal   = dd(gl);
ddGoal.Items = {'Fastest clock', 'Lowest power', 'Smallest area', 'Balanced PPA'};
btnRec = uibutton(gl, 'Text', 'Recommend best config', 'BackgroundColor', acc, ...
    'FontColor', [0 0 0], 'FontWeight', 'bold', 'ButtonPushedFcn', @(~,~) onRecommend());
btnExp = uibutton(gl, 'Text', 'Export OpenLane package', 'BackgroundColor', okC, ...
    'FontColor', [0 0 0], 'FontWeight', 'bold', 'ButtonPushedFcn', @(~,~) onExport());
btnWeb = uibutton(gl, 'Text', 'Build web app', 'BackgroundColor', fld, ...
    'FontColor', fg, 'FontWeight', 'bold', 'ButtonPushedFcn', @(~,~) onWeb());
btnRec.Layout.Row = 13;  btnExp.Layout.Row = 14;  btnWeb.Layout.Row = 15;
lblMsg = uilabel(gl, 'Text', '', 'FontColor', mut, 'WordWrap', 'on');
lblMsg.Layout.Row = 16;

pM = uipanel(g1, 'Title', 'Prediction', 'BackgroundColor', pnl, 'ForegroundColor', fg, 'FontWeight', 'bold');
gm = uigridlayout(pM, [7 1], 'RowHeight', {'fit','fit','fit','fit','fit','fit','1x'}, 'BackgroundColor', pnl);
lblOut  = uilabel(gm, 'FontSize', 24, 'FontWeight', 'bold', 'FontColor', fg);
lblFreq = uilabel(gm, 'FontSize', 15, 'FontColor', mut);
lblArea = uilabel(gm, 'FontSize', 17, 'FontColor', fg);
lblPow  = uilabel(gm, 'FontSize', 17, 'FontColor', fg);
lblWns  = uilabel(gm, 'FontSize', 17, 'FontColor', fg);
lblMeas = uilabel(gm, 'FontSize', 13, 'FontColor', mut, 'WordWrap', 'on');
axProb  = uiaxes(gm);  styleAx(axProb);

gR = uigridlayout(g1, [2 1], 'RowHeight', {'1.3x', '1x'}, 'BackgroundColor', bg, 'Padding', [0 0 0 0]);
pMap = uipanel(gR, 'Title', 'P(PASS) map  -  clock vs utilisation (current density & strategy)', ...
    'BackgroundColor', pnl, 'ForegroundColor', fg, 'FontWeight', 'bold');
axMap = uiaxes(uigridlayout(pMap, [1 1], 'BackgroundColor', pnl));  styleAx(axMap);
pTop = uipanel(gR, 'Title', 'Top recommendations', 'BackgroundColor', pnl, 'ForegroundColor', fg, 'FontWeight', 'bold');
tblTop = uitable(uigridlayout(pTop, [1 1], 'BackgroundColor', pnl), 'RowName', {}, ...
    'BackgroundColor', [fld; pnl], 'ForegroundColor', fg);

% ===== TAB 2: DATA =====
g2 = uigridlayout(t2, [1 2], 'ColumnWidth', {'1x', '1.6x'}, 'BackgroundColor', bg);
uitextarea(g2, 'Value', rep, 'Editable', 'off', 'FontName', 'Consolas', 'FontSize', 13, ...
    'BackgroundColor', pnl, 'FontColor', fg);
uitable(g2, 'Data', T, 'BackgroundColor', [fld; pnl], 'ForegroundColor', fg);

% ===== TAB 3: MODELS =====
g3 = uigridlayout(t3, [1 3], 'ColumnWidth', {'1x', '1x', '1x'}, 'BackgroundColor', bg);
pCM = uipanel(g3, 'Title', 'PASS / FAIL classifier (25% hold-out)', 'BackgroundColor', 'w', 'FontWeight', 'bold');
cm = confusionchart(pCM, M.clfTrue, M.clfPred);
cm.Title = sprintf('%s  -  accuracy %.1f %%', M.clfName, 100*M.clfAcc);
cm.RowSummary = 'row-normalized';
axAP = uiaxes(g3);  styleAx(axAP);
scatter(axAP, M.power.yTest, M.power.yPred, 28, acc, 'filled');  hold(axAP, 'on');
lim = [min(M.power.yTest) max(M.power.yTest)];
plot(axAP, lim, lim, '--', 'Color', mut);  hold(axAP, 'off');
axAP.XScale = 'log';  axAP.YScale = 'log';
title(axAP, sprintf('Power: predicted vs actual (MAPE %.2f %%)', M.power.err), 'Color', fg);
xlabel(axAP, 'actual (mW)');  ylabel(axAP, 'predicted (mW)');
cmpTxt = {'MODEL COMPARISON  (same 25 % hold-out)'; ''};
for q = 1:numel(M.cmp)
    e = M.cmp(q);
    cmpTxt{end+1, 1} = sprintf('%s  [%s, %s]', e.target, e.metric, e.unit); %#ok<AGROW>
    for k = 1:numel(e.models)
        tag = '';
        if strcmp(e.models{k}, e.deployed), tag = '  <- deployed'; end
        cmpTxt{end+1, 1} = sprintf('   %-15s %9.3f%s', e.models{k}, e.err(k), tag); %#ok<AGROW>
    end
    cmpTxt{end+1, 1} = ''; %#ok<AGROW>
end
cmpTxt = [cmpTxt; {'Inputs: design, clock, util, density, strategy'; ...
    'Validation: random 25 % hold-out (same designs).'; ...
    'ai_accel has 0 passing runs -> no safe config.'}];
uitextarea(g3, 'Editable', 'off', 'FontName', 'Consolas', 'FontSize', 13, ...
    'BackgroundColor', pnl, 'FontColor', fg, 'Value', cmpTxt);

% ---- start ----
ddDesign.Items = cats;
for hh = [ddClock ddUtil ddDens ddStrat]
    hh.ValueChangedFcn = @(~,~) update();
end
ddDesign.ValueChangedFcn = @(~,~) onDesign();
if any(strcmp(cats, 'spm')), ddDesign.Value = 'spm'; end
onDesign();

%% ================= nested callbacks =================
    function onDesign()
        d = ddDesign.Value;  r = T(T.design == d, :);
        setItems(ddClock, unique(r.clock_period), @(v) sprintf('%.1f ns  (%.0f MHz)', v, 1000/v));
        setItems(ddUtil,  unique(r.core_util),    @(v) sprintf('%d %%', v));
        setItems(ddDens,  unique(r.density),      @(v) sprintf('%.1f', v));
        setItems(ddStrat, unique(r.synth_strategy), @(v) sprintf('strategy %d', v));
        p = r(r.outcome == 'PASS', :);
        if ~isempty(p)   % start on a known-good run
            ddClock.Value = p.clock_period(1); ddUtil.Value = p.core_util(1);
            ddDens.Value = p.density(1);       ddStrat.Value = p.synth_strategy(1);
        end
        tblTop.Data = table();
        lblMsg.Text = sprintf('%s: %d runs in sweep, %d PASS.', d, height(r), height(p));
        update();
    end

    function update()
        [d, c, u, dn, s] = current();
        R = cp_predict(M, cats, d, c, u, dn, s);
        [~, k] = max([R.pPass R.pTim R.pFlow]);
        names = {'PASS', 'TIMING FAIL', 'FLOW FAIL'};  cols = {okC, wrn, bad};
        lblOut.Text = sprintf('Predicted: %s  (%.0f %%)', names{k}, 100*max([R.pPass R.pTim R.pFlow]));
        lblOut.FontColor = cols{k};
        lblFreq.Text = sprintf('%s  @ %.0f MHz   |   util %d %%   density %.1f   strategy %d', d, 1000/c, u, dn, s);
        lblArea.Text = sprintf('Core area :  %.0f um^2', R.area);
        if R.pFlow > 0.5
            lblPow.Text = 'Power     :  - (flow likely crashes before routing)';
            lblWns.Text = 'WNS       :  -';
        else
            lblPow.Text = sprintf('Power     :  %.3f mW', R.power);
            lblWns.Text = sprintf('WNS       :  %+.3f ns  %s', R.wns, ternary(R.wns >= 0, '(meets timing)', '(violates)'));
        end
        m = T(T.design == d & abs(T.clock_period - c) < 1e-6 & T.core_util == u & ...
              abs(T.density - dn) < 1e-6 & T.synth_strategy == s, :);
        if isempty(m)
            lblMeas.Text = 'Not in the sweep -> pure ML prediction (verify with OpenROAD).';
        else
            lblMeas.Text = sprintf(['Measured in sweep: %s  |  area %.0f um^2  |  power %.3f mW  |  WNS %+.3f ns' ...
                '   (this run was in the training data)'], char(m.outcome(1)), m.core_area_um2(1), m.power_mW(1), m.wns(1));
        end
        % probability bars
        cla(axProb);
        b = bar(axProb, 1:3, [R.pPass R.pTim R.pFlow], 0.55, 'FaceColor', 'flat');
        b.CData = [okC; wrn; bad];
        axProb.XTick = 1:3;  axProb.XTickLabel = names;  axProb.YLim = [0 1.1];
        title(axProb, 'Outcome probability', 'Color', fg);
        v = [R.pPass R.pTim R.pFlow];
        for i = 1:3
            text(axProb, i, v(i) + 0.05, sprintf('%.0f%%', 100*v(i)), 'Color', fg, ...
                'HorizontalAlignment', 'center', 'FontWeight', 'bold');
        end
        drawMap(d, c, u, dn, s);
    end

    function drawMap(d, c, u, dn, s)
        clks = ddClock.ItemsData(:);  uts = ddUtil.ItemsData(:);
        [C, U] = ndgrid(clks, uts);
        R = cp_predict(M, cats, d, C(:), U(:), dn + 0*C(:), s + 0*C(:));
        P = reshape(R.pPass, size(C));
        cla(axMap);
        imagesc(axMap, P);  axMap.YDir = 'normal';  axMap.CLim = [0 1];
        colormap(axMap, interp1([0 0.5 1], [bad; wrn; okC], linspace(0, 1, 64)));
        axMap.XTick = 1:numel(uts);   axMap.XTickLabel = compose('%d%%', uts);
        axMap.YTick = 1:numel(clks);  axMap.YTickLabel = compose('%.1f ns', clks);
        xlabel(axMap, 'core utilisation');  ylabel(axMap, 'clock period');
        axMap.XLim = [0.5 numel(uts) + 0.5];  axMap.YLim = [0.5 numel(clks) + 0.5];
        for i = 1:numel(clks)
            for j = 1:numel(uts)
                text(axMap, j, i, sprintf('%.0f', 100*P(i, j)), 'HorizontalAlignment', 'center', ...
                    'Color', [0 0 0], 'FontSize', 10, 'FontWeight', 'bold');
            end
        end
        hold(axMap, 'on');
        plot(axMap, find(uts == u), find(abs(clks - c) < 1e-6), 's', 'MarkerSize', 30, ...
            'LineWidth', 3, 'Color', [1 1 1]);
        hold(axMap, 'off');
        title(axMap, sprintf('%s  |  density %.1f  |  strategy %d   (white box = current)', d, dn, s), 'Color', fg);
    end

    function onRecommend()
        d = ddDesign.Value;
        [C, U, Dn, Sg] = ndgrid(ddClock.ItemsData, ddUtil.ItemsData, ddDens.ItemsData, ddStrat.ItemsData);
        C = C(:); U = U(:); Dn = Dn(:); Sg = Sg(:);
        R = cp_predict(M, cats, d, C, U, Dn, Sg);
        okIdx = find(R.pPass >= 0.6);
        if isempty(okIdx)
            [pm, i] = max(R.pPass);
            uialert(fig, sprintf(['No configuration of "%s" is predicted to PASS (best P(PASS) = %.0f %%).\n\n' ...
                'The sweep has no passing run for this design, so the model has nothing to learn "good" from. ' ...
                'Re-run OpenLane with longer clock periods / lower utilisation, add the runs to the CSV and retrain.'], ...
                d, 100*pm), 'No safe configuration', 'Icon', 'warning');
            setKnobs(C(i), U(i), Dn(i), Sg(i));  return
        end
        nz = @(x) (x - min(x)) ./ (max(x) - min(x) + eps);
        switch ddGoal.Value
            case 'Fastest clock',  key = C + 1e-3*nz(R.power);
            case 'Lowest power',   key = R.power;
            case 'Smallest area',  key = R.area + 1e-3*nz(R.power);
            otherwise,             key = nz(C) + nz(R.power) + nz(R.area);
        end
        key = key - 0.05*R.pPass;              % prefer the more confident option on ties
        [~, o] = sort(key(okIdx));  top = okIdx(o(1:min(8, end)));
        tblTop.Data = table((1:numel(top))', C(top), round(1000./C(top)), U(top), Dn(top), Sg(top), ...
            round(100*R.pPass(top)), round(R.area(top)), round(R.power(top), 3), round(R.wns(top), 3), ...
            'VariableNames', {'Rank', 'Clock_ns', 'MHz', 'Util', 'Density', 'Strategy', 'P_PASS_pct', ...
            'Area_um2', 'Power_mW', 'WNS_ns'});
        setKnobs(C(top(1)), U(top(1)), Dn(top(1)), Sg(top(1)));
        lblMsg.Text = sprintf('Searched %d configs, %d predicted to PASS (P >= 60%%). Best for "%s" loaded.', ...
            numel(C), numel(okIdx), ddGoal.Value);
    end

    function onExport()
        [d, c, u, dn, s] = current();
        R = cp_predict(M, cats, d, c, u, dn, s);
        name = sprintf('%s_c%03d_u%d_d%d_s%d', d, round(10*c), u, round(10*dn), s);
        out = fullfile(pwd, 'packages', name);
        if ~exist(fullfile(out, 'src'), 'dir'), mkdir(fullfile(out, 'src')); end

        cfg = struct('DESIGN_NAME', d, 'VERILOG_FILES', 'dir::src/*.v', 'CLOCK_PORT', 'clk', ...
            'CLOCK_PERIOD', c, 'FP_CORE_UTIL', u, 'PL_TARGET_DENSITY', dn, ...
            'SYNTH_STRATEGY', sprintf('AREA %d', s), 'BASE_SDC_FILE', 'dir::constraints.sdc');
        writeTxt(fullfile(out, 'config.json'), prettyJson(cfg));

        writeTxt(fullfile(out, 'constraints.sdc'), sprintf([ ...
            '# Generated by CircuitPilot Flow Studio\n' ...
            'create_clock -name clk -period %.2f [get_ports clk]\n' ...
            'set_input_delay  %.2f -clock clk [delete_from_list [all_inputs] [get_ports clk]]\n' ...
            'set_output_delay %.2f -clock clk [all_outputs]\n' ...
            'set_clock_uncertainty 0.25 [get_clocks clk]\n'], c, 0.2*c, 0.2*c));

        writeTxt(fullfile(out, 'run_flow.sh'), sprintf([ ...
            '#!/bin/bash\n# Copy your %s RTL (*.v) into ./src first.\n\n' ...
            '# OpenLane 2:\nopenlane config.json\n\n' ...
            '# OpenLane 1 (run from the OpenLane folder instead):\n' ...
            '# ./flow.tcl -design %s -tag cp_%s\n'], d, out, name));

        pred = struct('design', d, 'clock_period_ns', c, 'freq_MHz', round(1000/c, 1), ...
            'core_util', u, 'density', dn, 'synth_strategy', s, ...
            'P_PASS', round(R.pPass, 3), 'P_TIMING_FAIL', round(R.pTim, 3), 'P_FLOW_FAIL', round(R.pFlow, 3), ...
            'pred_core_area_um2', round(R.area, 1), 'pred_power_mW', round(R.power, 4), ...
            'pred_wns_ns', round(R.wns, 4), 'model', 'CircuitPilot bagged trees', 'generated', char(datetime('now')));
        writeTxt(fullfile(out, 'prediction.json'), prettyJson(pred));

        writeTxt(fullfile(out, 'README.txt'), sprintf([ ...
            'CircuitPilot package for %s\n\n' ...
            'config.json      OpenLane config (CLOCK_PERIOD, FP_CORE_UTIL, PL_TARGET_DENSITY, SYNTH_STRATEGY)\n' ...
            'constraints.sdc  clock constraint\nprediction.json  what the ML model expects\n' ...
            'run_flow.sh      how to launch the flow\nsrc/             put the RTL here\n\n' ...
            'Note: sweep strategy index %d was mapped to "AREA %d". If your sweep script used\n' ...
            'DELAY strategies, change SYNTH_STRATEGY in config.json.\n\n' ...
            'After the run, compare the real area/power/WNS with prediction.json, add the\n' ...
            'row to sweep_results_backup.csv and re-run CircuitPilot_FlowStudio to retrain.\n'], name, s, s));

        edaMsg = '';
        try
            if strcmp(d, 'spm')
                m = T(T.design == d & abs(T.clock_period - c) < 1e-6 & T.core_util == u & ...
                      abs(T.density - dn) < 1e-6 & T.synth_strategy == s, :);
                cp_write_eda(fullfile(out, 'eda_playground'), d, c, u, dn, s, R, m);
                edaMsg = sprintf('\n\neda_playground\\design.sv + testbench.sv ready for EDA Playground.');
            end
        catch err
            edaMsg = sprintf('\n\n(EDA Playground files skipped: %s)', err.message);
        end
        lblMsg.Text = ['Package written: ' out];
        uialert(fig, [sprintf('Package exported to:\n%s\n\nconfig.json, constraints.sdc, prediction.json, run_flow.sh, README.txt', out) edaMsg], ...
            'Export done', 'Icon', 'success');
    end

    function onWeb()
        try
            f = cp_build_web(T, M, rep, cats);
            lblMsg.Text = ['Web app built: ' f];
            uialert(fig, sprintf('Web app written to:\n%s\n\nOpen it in a browser, or upload the webapp folder to GitHub Pages / Netlify.', f), ...
                'Web app ready', 'Icon', 'success');
            try web(f, '-browser'); catch, end
        catch err
            uialert(fig, err.message, 'Web build failed');
        end
    end

%% ================= small nested helpers =================
    function [d, c, u, dn, s] = current()
        d = ddDesign.Value;  c = ddClock.Value;  u = ddUtil.Value;
        dn = ddDens.Value;   s = ddStrat.Value;
    end

    function setKnobs(c, u, dn, s)
        ddClock.Value = c; ddUtil.Value = u; ddDens.Value = dn; ddStrat.Value = s;
        update();
    end

    function h = lab(parent, txt)
        h = uilabel(parent, 'Text', txt, 'FontColor', mut, 'FontWeight', 'bold');
    end

    function h = dd(parent)
        h = uidropdown(parent, 'BackgroundColor', fld, 'FontColor', fg, 'FontSize', 13);
    end

    function styleAx(ax)
        ax.Color = pnl;  ax.XColor = fg;  ax.YColor = fg;  ax.GridColor = mut;
        ax.Box = 'on';   ax.FontSize = 11;
        try ax.BackgroundColor = pnl; catch, end
    end
end

%% =================== LOCAL FUNCTIONS ===================
function [T, rep] = cp_clean(f)
raw = readtable(f, 'TreatAsMissing', {'N/A', 'NA'}, 'TextType', 'string');
n0 = height(raw);  nNA = sum(any(ismissing(raw), 2));
T = raw;  T.row = (1:n0)';

% duplicate tags: keep the copy with the most valid (non-NaN, non -1) fields
isNum = varfun(@isnumeric, T, 'OutputFormat', 'uniform');
num = T{:, isNum};
info = sum(~isnan(num) & num ~= -1, 2);
[~, ord] = sort(info, 'descend');
Ts = T(ord, :);
[~, ia] = unique(Ts.tag, 'stable');
T = sortrows(Ts(ia, :), 'row');
nDup = n0 - height(T);

% empty runs (flow never produced a floorplan)
empty = isnan(T.core_area_um2) | T.core_area_um2 == -1;
nEmpty = sum(empty);  T(empty, :) = [];

% outcome label
routed = ~isnan(T.critical_path_ns) & T.critical_path_ns ~= -1;
o = repmat("FLOW_FAIL", height(T), 1);
o(routed & T.status == "PASS") = "PASS";
o(routed & T.status ~= "PASS") = "TIMING_FAIL";
T.outcome = categorical(o, ["PASS" "TIMING_FAIL" "FLOW_FAIL"]);

% -1 sentinels -> NaN
for v = ["spef_wns" "spef_tns" "critical_path_ns" "power_typical_internal_uW" ...
         "power_typical_switching_uW" "power_typical_leakage_uW"]
    x = T.(v);  x(x == -1) = NaN;  T.(v) = x;
end
T.wns(~routed) = NaN;  T.tns(~routed) = NaN;

% total power: header says uW but magnitudes are watts -> convert to mW
T.power_mW = 1000 * (T.power_typical_internal_uW + T.power_typical_switching_uW + T.power_typical_leakage_uW);
T.design = categorical(T.design);

T = T(:, {'design', 'tag', 'clock_period', 'freq_mhz', 'core_util', 'density', 'synth_strategy', ...
          'core_area_um2', 'cell_count', 'wns', 'tns', 'critical_path_ns', 'power_mW', 'outcome'});

rep = {
    'PREPROCESSING REPORT'
    '===================='
    sprintf('Raw file             : %d rows x %d columns', n0, width(raw))
    sprintf('Rows containing N/A  : %d  (read as missing)', nNA)
    sprintf('Duplicate run tags   : %d removed (kept most complete copy)', nDup)
    sprintf('Empty runs (no area) : %d removed', nEmpty)
    '-1 sentinels         : -> NaN in spef / critical path / power'
    'Power                : internal+switching+leakage -> power_mW'
    '                       (header says uW, values are W, x1000)'
    'Label  outcome       : PASS        = routed + signoff pass'
    '                       TIMING_FAIL = routed but signoff fail'
    '                       FLOW_FAIL   = crashed before routing'
    'Kept 14 columns, dropped spef_*, status, split power columns'
    sprintf('CLEAN TABLE          : %d rows  -> saved sweep_clean.csv', height(T))
    ''
    'RUNS PER DESIGN        PASS  TIM_FAIL  FLOW_FAIL'};
ds = categories(T.design);
for i = 1:numel(ds)
    r = T.outcome(T.design == ds{i});
    rep{end+1, 1} = sprintf('%-20s %6d %9d %10d', ds{i}, sum(r == 'PASS'), ...
        sum(r == 'TIMING_FAIL'), sum(r == 'FLOW_FAIL')); %#ok<AGROW>
end
rep = [rep; {''; 'WHAT THE DATA SAYS'
    '- Area is set by utilisation + synth strategy'
    '  (lower util -> bigger core).'
    '- Low density with high util -> placement crash'
    '  (density 0.4 fails for util >= 40 %).'
    '- picorv32 only passes at long clocks (8-10 ns),'
    '  or 5-6 ns with synthesis strategy 3.'
    '- ai_accel: only 4 ns tried, never passes.'}];
end

function M = cp_train(T)
% Trains 3 model families for every target, compares them on the same
% 25% hold-out, and keeps the best one (retrained on all data) for the app.
X = T(:, {'design', 'clock_period', 'core_util', 'density', 'synth_strategy'});
y = T.outcome;
names = {'Random Forest', 'Boosted Trees', 'Neural Network'};
rng(1);
cv = cvpartition(y, 'HoldOut', 0.25);  tr = training(cv);  te = test(cv);
accs = nan(1, 3);  preds = cell(1, 3);
for k = 1:3
    try
        mdl = cp_fitClf(k, X(tr, :), y(tr));
        yp = predict(mdl, X(te, :));
        accs(k) = mean(string(yp) == string(y(te)));  preds{k} = yp;
        fprintf('  Outcome   %-15s accuracy %.1f %%\n', names{k}, 100*accs(k));
    catch err
        fprintf('  Outcome   %-15s skipped (%s)\n', names{k}, err.message);
    end
end
[~, best] = max(accs);
% Boosted classifier scores are not probabilities, so the app deploys the
% best of Random Forest / Neural Network (both give P(PASS)).
pa = accs;  pa(2) = NaN;  [~, dep] = max(pa);
M.clfTrue = categorical(string(y(te)));
M.clfPred = categorical(string(preds{dep}));
M.clfAcc  = accs(dep);
M.clfName = names{dep};
M.clf = cp_fitClf(dep, X, y);
M.cmp = struct('target', 'Outcome (PASS / FAIL)', 'metric', 'accuracy', 'unit', '%', ...
    'higherBetter', true, 'models', {names}, 'err', {round(100*accs, 2)}, ...
    'best', names{best}, 'deployed', names{dep});

routed = T.outcome ~= 'FLOW_FAIL';
M.area  = cp_trainReg(X, T.core_area_um2, true(height(T), 1), false, 'mape', 'Core area');
M.power = cp_trainReg(X, T.power_mW, routed, true, 'mape', 'Total power');
M.wns   = cp_trainReg(X, T.wns, routed, false, 'mae', 'WNS (timing)');
M.cmp = [M.cmp, M.area.cmp, M.power.cmp, M.wns.cmp];
end

function mdl = cp_fitClf(k, X, y)
rng(1);
switch k
    case 1
        mdl = fitcensemble(X, y, 'Method', 'Bag', 'NumLearningCycles', 200, ...
            'Learners', templateTree('Reproducible', true));
    case 2
        mdl = fitcensemble(X, y, 'Method', 'AdaBoostM2', 'NumLearningCycles', 200, ...
            'LearnRate', 0.2, 'Learners', templateTree('MaxNumSplits', 20));
    case 3
        mdl = fitcnet(X, y, 'LayerSizes', [32 16], 'Standardize', true, 'IterationLimit', 1500);
end
end

function R = cp_trainReg(X, y, mask, useLog, metric, label)
X = X(mask, :);  y = y(mask);
ok = ~isnan(y);  X = X(ok, :);  y = y(ok);
yt = y;  if useLog, yt = log10(y); end
names = {'Random Forest', 'Boosted Trees', 'Neural Network'};
rng(1);
cv = cvpartition(numel(y), 'HoldOut', 0.25);  tr = training(cv);  te = test(cv);
errs = nan(1, 3);  P = cell(1, 3);
for k = 1:3
    try
        m = cp_fitReg(k, X(tr, :), yt(tr));
        p = m.mu + m.sd * predict(m.mdl, X(te, :));
        if useLog, p = 10.^p; end
        if strcmp(metric, 'mape')
            errs(k) = mean(abs(p - y(te)) ./ abs(y(te))) * 100;
        else
            errs(k) = mean(abs(p - y(te)));
        end
        P{k} = p;
        fprintf('  %-12s %-15s error %.4f\n', label, names{k}, errs(k));
    catch err
        fprintf('  %-12s %-15s skipped (%s)\n', label, names{k}, err.message);
    end
end
[~, b] = min(errs);
R.yTest = y(te);  R.yPred = P{b};  R.err = errs(b);  R.best = names{b};
m = cp_fitReg(b, X, yt);
R.mdl = m.mdl;  R.mu = m.mu;  R.sd = m.sd;  R.useLog = useLog;
if strcmp(metric, 'mape'), mt = 'MAPE'; un = '%'; else, mt = 'MAE'; un = 'ns'; end
R.cmp = struct('target', label, 'metric', mt, 'unit', un, 'higherBetter', false, ...
    'models', {names}, 'err', {round(errs, 4)}, 'best', names{b}, 'deployed', names{b});
end

function m = cp_fitReg(k, X, y)
m.mu = 0;  m.sd = 1;  rng(1);
switch k
    case 1
        m.mdl = fitrensemble(X, y, 'Method', 'Bag', 'NumLearningCycles', 150, ...
            'Learners', templateTree('NumVariablesToSample', 'all', 'Reproducible', true));
    case 2
        m.mdl = fitrensemble(X, y, 'Method', 'LSBoost', 'NumLearningCycles', 300, ...
            'LearnRate', 0.1, 'Learners', templateTree('MaxNumSplits', 16));
    case 3   % neural nets train better on a standardised target
        m.mu = mean(y);  m.sd = std(y);  if m.sd == 0, m.sd = 1; end
        m.mdl = fitrnet(X, (y - m.mu) / m.sd, 'LayerSizes', [32 16], ...
            'Standardize', true, 'IterationLimit', 1500);
end
end

function R = cp_predict(M, cats, d, c, u, dn, s)
n = numel(c);
Xq = table(categorical(repmat(string(d), n, 1), cats), c(:), u(:), dn(:), s(:), ...
    'VariableNames', {'design', 'clock_period', 'core_util', 'density', 'synth_strategy'});
[~, sc] = predict(M.clf, Xq);
nm = string(M.clf.ClassNames);
R.pPass = sc(:, nm == "PASS");  R.pTim = sc(:, nm == "TIMING_FAIL");  R.pFlow = sc(:, nm == "FLOW_FAIL");
R.area  = M.area.mu  + M.area.sd  * predict(M.area.mdl, Xq);
R.power = 10.^(M.power.mu + M.power.sd * predict(M.power.mdl, Xq));
R.wns   = M.wns.mu   + M.wns.sd   * predict(M.wns.mdl, Xq);
end

function outFile = cp_build_web(T, M, rep, cats)
% Export every prediction the MATLAB models make (all knob combinations of
% every design) + metrics into a self-contained web page.
here = fileparts(mfilename('fullpath'));
tpl = fullfile(here, 'CircuitPilot_web_template.html');
if ~isfile(tpl), tpl = fullfile(pwd, 'CircuitPilot_web_template.html'); end
if ~isfile(tpl)
    error('CircuitPilot_web_template.html not found. Put it next to CircuitPilot_FlowStudio.m');
end
key = @(d, c, u, dn, s) sprintf('%s|%.2f|%d|%.2f|%d', d, c, u, dn, s);
mk = containers.Map();
for i = 1:height(T)
    mk(key(char(T.design(i)), T.clock_period(i), T.core_util(i), T.density(i), T.synth_strategy(i))) = i;
end
D = struct([]);
for k = 1:numel(cats)
    d = cats{k};  r = T(T.design == d, :);
    kc = unique(r.clock_period)'; ku = unique(r.core_util)'; kd = unique(r.density)'; ks = unique(r.synth_strategy)';
    [C, U, Dn, S] = ndgrid(kc, ku, kd, ks);
    C = C(:); U = U(:); Dn = Dn(:); S = S(:);
    R = cp_predict(M, cats, d, C, U, Dn, S);
    n = numel(C);
    mo = repmat({''}, n, 1);  ma = nan(n, 1);  mp = nan(n, 1);  mw = nan(n, 1);
    for i = 1:n
        kk = key(d, C(i), U(i), Dn(i), S(i));
        if isKey(mk, kk)
            j = mk(kk);
            mo{i} = char(T.outcome(j));  ma(i) = T.core_area_um2(j);
            mp(i) = T.power_mW(j);       mw(i) = T.wns(j);
        end
    end
    g = struct('c', {C}, 'u', {U}, 'd', {Dn}, 's', {S}, ...
        'pp', {round(R.pPass, 3)}, 'pt', {round(R.pTim, 3)}, 'pf', {round(R.pFlow, 3)}, ...
        'area', {round(R.area, 1)}, 'pow', {round(R.power, 4)}, 'wns', {round(R.wns, 4)}, ...
        'mo', {mo}, 'ma', {round(ma, 1)}, 'mp', {round(mp, 4)}, 'mw', {round(mw, 4)});
    e = struct('name', d, 'clocks', {kc}, 'utils', {ku}, 'dens', {kd}, 'strats', {ks}, ...
        'nRuns', height(r), 'nPass', sum(r.outcome == 'PASS'), ...
        'nTim', sum(r.outcome == 'TIMING_FAIL'), 'nFlow', sum(r.outcome == 'FLOW_FAIL'), 'grid', g);
    D = [D, e]; %#ok<AGROW>
end
eda = struct('design', '', 'tb', '');
fd = fullfile(here, 'CircuitPilot_spm_design.sv');  ft = fullfile(here, 'CircuitPilot_tb_template.sv');
if ~isfile(fd), fd = fullfile(pwd, 'CircuitPilot_spm_design.sv'); end
if ~isfile(ft), ft = fullfile(pwd, 'CircuitPilot_tb_template.sv'); end
if isfile(fd) && isfile(ft)
    eda.design = fileread(fd);  eda.tb = fileread(ft);
else
    warning('EDA Playground templates not found - web app will not offer the EDA export.');
end
order = {'PASS', 'TIMING_FAIL', 'FLOW_FAIL'};
cmat = confusionmat(cellstr(M.clfTrue), cellstr(M.clfPred), 'Order', order);
data = struct( ...
    'generated', char(datetime('now', 'Format', 'yyyy-MM-dd HH:mm')), ...
    'tool', ['MATLAB ' version], ...
    'nRows', height(T), ...
    'metrics', struct('clfAcc', round(100*M.clfAcc, 2), 'areaErr', round(M.area.err, 3), ...
                      'powErr', round(M.power.err, 3), 'wnsErr', round(M.wns.err, 4)), ...
    'confusion', struct('labels', {order}, 'm', {cmat}), ...
    'comparison', M.cmp, ...
    'deployed', struct('outcome', M.clfName, 'area', M.area.best, 'power', M.power.best, 'wns', M.wns.best), ...
    'powerTest', struct('a', {round(M.power.yTest, 4)}, 'p', {round(M.power.yPred, 4)}), ...
    'report', {rep}, ...
    'eda', eda, ...
    'designs', D);
js = jsonencode(data);
js = strrep(js, '</', '<\/');
html = fileread(tpl);
html = strrep(html, '/*__CIRCUITPILOT_DATA__*/null', js);
outDir = fullfile(pwd, 'webapp');
if ~exist(outDir, 'dir'), mkdir(outDir); end
outFile = fullfile(outDir, 'index.html');
writeTxt(outFile, html);
writeTxt(fullfile(outDir, 'circuitpilot_web.json'), js);
fprintf('Web app written to %s\n', outFile);
end

function cp_write_eda(outDir, d, c, u, dn, s, R, m)
% Fill the EDA Playground testbench template with this configuration's ML prediction.
here = fileparts(mfilename('fullpath'));
fd = fullfile(here, 'CircuitPilot_spm_design.sv');  ft = fullfile(here, 'CircuitPilot_tb_template.sv');
if ~isfile(fd), fd = fullfile(pwd, 'CircuitPilot_spm_design.sv'); end
if ~isfile(ft), ft = fullfile(pwd, 'CircuitPilot_tb_template.sv'); end
if ~isfile(fd) || ~isfile(ft), error('CircuitPilot_spm_design.sv / CircuitPilot_tb_template.sv not found'); end
names = {'PASS', 'TIMING FAIL', 'FLOW FAIL'};
[~, k] = max([R.pPass R.pTim R.pFlow]);
if isempty(m), src = 'pure ML prediction - never run in the sweep';
else, src = ['also measured in the sweep: ' char(m.outcome(1))]; end
v = {'GEN', char(datetime('now', 'Format', 'yyyy-MM-dd HH:mm')); 'SOURCE', src; 'DESIGN', d; ...
     'CLK_NS', sprintf('%.2f', c); 'FREQ', sprintf('%.0f', 1000/c); 'UTIL', sprintf('%d', u); ...
     'DENS', sprintf('%.1f', dn); 'STRAT', sprintf('%d', s); 'VERDICT', names{k}; ...
     'P_PASS', sprintf('%.0f', 100*R.pPass); 'AREA', sprintf('%.0f', R.area); ...
     'POWER', sprintf('%.3f', R.power); 'WNS', sprintf('%.3f', R.wns); 'ML_PASS', sprintf('%d', k == 1)};
tb = fileread(ft);
for i = 1:size(v, 1), tb = strrep(tb, ['{{' v{i, 1} '}}'], v{i, 2}); end
if ~exist(outDir, 'dir'), mkdir(outDir); end
writeTxt(fullfile(outDir, 'design.sv'), fileread(fd));
writeTxt(fullfile(outDir, 'testbench.sv'), tb);
end

function setItems(h, vals, fmt)
vals = vals(:)';
h.Items = arrayfun(fmt, vals, 'UniformOutput', false);
h.ItemsData = vals;
end

function s = prettyJson(x)
try
    s = jsonencode(x, 'PrettyPrint', true);
catch
    s = strrep(jsonencode(x), ',"', sprintf(',\n  "'));
end
end

function writeTxt(f, txt)
fid = fopen(f, 'w', 'n', 'UTF-8');  fprintf(fid, '%s', txt);  fclose(fid);
end

function out = ternary(cond, a, b)
if cond, out = a; else, out = b; end
end
