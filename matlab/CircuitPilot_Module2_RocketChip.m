%% CircuitPilot AI - MODULE 2: Processor PPA Prediction (RocketChip)
% Data: OpenPPA-Arch (MIT licence) -> RocketChipPPAResult/RocketChip_PPA_Data.csv
%   github.com/HKUSTGZ-MICS-LYU/OpenPPA-Arch
% 200 RISC-V RocketChip processor designs x 4 clock frequencies = 800 rows.
% Each design was pushed through a full chip back-end flow (floorplan ->
% placement -> CTS -> route -> chipfinish) and its Area, Power and Timing
% were measured.
% QUESTION: can ML predict a chip's PPA from its architecture settings,
% BEFORE running hours of EDA tools?
%
% Press Run for everything, or run one section at a time (Ctrl+Enter).
% Outputs: m2_results.csv, m2_explore.png, m2_pred_vs_actual.png, m2_importance.png
clc; clear; close all;
here = fileparts(mfilename('fullpath'));          % run from this script's folder
if isfile(fullfile(here, 'RocketChip_PPA_Data.csv')), cd(here); end

%% 1. LOAD
T = readtable('RocketChip_PPA_Data.csv', 'VariableNamingRule', 'preserve');
fprintf('%d rows, %d columns\n', height(T), width(T));
feats = {'nRAS','nBTBEntries','nBHTEntries','nICacheSets','nICacheWays', ...
         'nICacheTLBWays','MulDivUnroll','useVM','nDCacheSets','nDCacheWays', ...
         'nDCacheTLBWays','nMSHRs','Frequency'};
targets = {'chipfinish_Total_Area', ...                  % Area (um^2)
           'chipfinish_Typical_Total_Power(nW)', ...     % Power (nW)
           'chipfinish_FUNC_Typical_(Setup)_WNS'};       % Timing slack (ns)
tNames = {'Area', 'Power', 'WNS'};
% THEORY - what the features mean (learn these, they are processor architecture):
%  nICacheSets/Ways, nDCacheSets/Ways : instruction / data cache size & associativity
%  nBTBEntries, nBHTEntries, nRAS     : branch prediction hardware
%  nICacheTLBWays, nDCacheTLBWays     : address-translation buffers
%  MulDivUnroll : how fast the multiply/divide unit is (more = bigger, faster)
%  useVM : virtual memory support,  nMSHRs : outstanding cache misses allowed
% Targets: Area = silicon size, Power = consumption, WNS (worst negative slack)
%  = timing margin. WNS > 0 -> chip meets its clock; WNS < 0 -> too slow.

%% 2. CLEAN - remove failed back-end runs (missing labels)
bad = any(ismissing(T(:, targets)), 2);
fprintf('Removing %d failed runs\n', sum(bad));
T = T(~bad, :);

%% 3. EXPLORE - always look before you train
fig3 = figure('Name', 'Targets vs frequency', 'Color', 'w', 'Position', [80 80 1000 340]);
for k = 1:3
    subplot(1,3,k);
    boxplot(T.(targets{k}), T.Frequency); grid on;
    xlabel('Frequency (MHz)'); title(tNames{k});
end
exportgraphics(fig3, 'm2_explore.png', 'Resolution', 200);
% THINK: Which target barely changes with frequency? Which one changes
% massively? (Physics: dynamic power P = a*C*V^2*f grows with f; a faster
% clock leaves less time per cycle, so WNS shrinks.)

%% 4. SPLIT BY DESIGN, not by row  <-- most important idea in this file
% Each design appears 4 times (4 frequencies). A random row split would put
% the SAME processor in train and test -> the model "remembers" it -> fake score.
designs = unique(T.Design);
rng(1);
testDesigns = designs(randperm(numel(designs), round(0.25*numel(designs))));
isTest = ismember(T.Design, testDesigns);
X = T{:, feats};
X(:, end) = log10(X(:, end));            % frequency spans 100..4000 -> log scale
F = T.Frequency;
fprintf('Train: %d rows / %d designs   Test: %d rows / %d UNSEEN designs\n', ...
    sum(~isTest), numel(designs)-numel(testDesigns), sum(isTest), numel(testDesigns));

%% 5. TRAIN + TEST: naive baseline + 3 models, for each target
results = table();
best = struct();
for k = 1:3
    y = T.(targets{k});
    if k == 2, y = log10(y); end         % power spans 1e6..1e8 nW -> log scale
    Xtr = X(~isTest,:); ytr = y(~isTest); Xte = X(isTest,:);

    % (0) NAIVE baseline: just predict the training average for that frequency
    [gf, fvals] = findgroups(F(~isTest));
    fmean = splitapply(@mean, ytr, gf);
    [~, loc] = ismember(F(isTest), fvals);
    pNaive = fmean(loc);

    % (1) Random Forest: 300 trees, each on a random sample, average them
    % 'NumPredictorsToSample','all': every split may use all 13 inputs.
    % (Default is 1/3 of them, which hurt us because a few knobs dominate.)
    rf = TreeBagger(300, Xtr, ytr, 'Method', 'regression', ...
                    'OOBPredictorImportance', 'on', 'NumPredictorsToSample', 'all');
    pRF = predict(rf, Xte);

    % (2) Gradient-boosted trees: each new tree fixes the previous errors
    gbt = fitrensemble(Xtr, ytr, 'Method', 'LSBoost', 'NumLearningCycles', 300, ...
                       'LearnRate', 0.1, 'Learners', templateTree('MaxNumSplits', 20));
    pGBT = predict(gbt, Xte);

    % (3) Neural network (MLP): scale inputs AND the target, or it fails
    mu = mean(ytr); sd = std(ytr);
    nn = fitrnet(Xtr, (ytr - mu)/sd, 'Standardize', true, 'LayerSizes', [32 16], ...
                 'IterationLimit', 2000);
    pNN = predict(nn, Xte)*sd + mu;

    preds = {pNaive, pRF, pGBT, pNN};
    mNames = {'Naive (freq mean)', 'Random Forest', 'Boosted Trees', 'Neural Net'};
    yte = y(isTest);
    for j = 1:4
        [mae, mape, r2, r2w] = cp_metrics(yte, preds{j}, F(isTest), k == 2);
        results = [results; table(string(tNames{k}), string(mNames{j}), mae, mape, r2, r2w, ...
            'VariableNames', {'Target','Model','MAE','MAPE_pct','R2','R2_withinFreq'})]; %#ok<AGROW>
    end
    best.(tNames{k}) = struct('y', yte, 'p', pGBT, 'rf', rf);
end
disp(results)
writetable(results, 'm2_results.csv');

%% 6. READ THE RESULTS LIKE A SCIENTIST
% R2          : how much of the variation the model explains overall.
% R2_withinFreq: how much it explains AFTER removing the frequency effect,
%                i.e. what it learned from the ARCHITECTURE itself.
% THINK 1 (Area): which model wins? Is the error small enough to be useful?
% THINK 2 (Power): the NAIVE model already gets a high R2. Why? Which number
%                  shows the real skill of the ML models?
% THINK 3 (WNS): every model, even naive, shows R2 ~ 1.000. Is that a great
%                result or a trap? Look at R2_withinFreq before answering.

%% 7. PLOTS: predicted vs actual (boosted trees, unseen designs)
fig7 = figure('Name', 'Predicted vs actual', 'Color', 'w', 'Position', [80 80 1000 340]);
for k = 1:3
    subplot(1,3,k);
    yt = best.(tNames{k}).y; pp = best.(tNames{k}).p;
    if k == 2, yt = 10.^yt; pp = 10.^pp; end
    scatter(yt, pp, 12, log10(F(isTest)), 'filled'); hold on;
    lims = [min([yt; pp]) max([yt; pp])]; plot(lims, lims, 'r--'); hold off;
    xlabel('Actual'); ylabel('Predicted'); title([tNames{k} ' (boosted trees)']); grid on; axis square;
end
exportgraphics(fig7, 'm2_pred_vs_actual.png', 'Resolution', 200);

%% 8. WHICH ARCHITECTURE SETTINGS COST AREA? (feature importance)
imp = best.Area.rf.OOBPermutedPredictorDeltaError;
[~, order] = sort(imp, 'descend');
fig8 = figure('Name', 'What drives area', 'Color', 'w');
barh(imp(order)); yticks(1:numel(feats)); yticklabels(feats(order));
set(gca, 'YDir', 'reverse'); xlabel('Importance'); title('Random forest: drivers of chip area');
exportgraphics(fig8, 'm2_importance.png', 'Resolution', 200);
% THINK: do the top features make hardware sense? (Caches = big SRAM blocks.)

%% YOUR EXPERIMENTS (this is where the learning happens)
% E1. Remove the target scaling from the neural net (fit on ytr directly,
%     predict without *sd+mu). Re-run section 5. What happens to Power? Why?
% E2. Replace the design-based split with a random ROW split
%     (isTest = rand(height(T),1) < 0.25). Do the scores go up? Is that honest?
% E3. Remove 'Frequency' from feats. What happens to Power and WNS?
% E4. Change NumLearningCycles 300 -> 30 -> 1000. Plot test MAE vs cycles.

%% helper: metrics (power is in log10 -> convert back before scoring)
function [mae, mape, r2, r2w] = cp_metrics(yt, yp, f, isLog)
if isLog, yt = 10.^yt; yp = 10.^yp; end
mae  = mean(abs(yt - yp));
mape = 100 * mean(abs(yt - yp) ./ abs(yt));
r2   = 1 - sum((yt - yp).^2) / sum((yt - mean(yt)).^2);
g = findgroups(f);
gm = splitapply(@mean, yt, g);
r2w  = 1 - sum((yt - yp).^2) / sum((yt - gm(g)).^2);
end
