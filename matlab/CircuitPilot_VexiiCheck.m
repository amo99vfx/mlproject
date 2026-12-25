%% CircuitPilot AI - Second processor family: VexiiRiscv (validation test)
% Data: OpenPPA-Arch (MIT licence) -> VexiiRiscvPPAResult/VexiiRiscv_PPA_Data.csv
% 200 VexiiRiscv RISC-V processors x 3 clocks (100/400/800 MHz) = 600 layouts.
% Each processor is described by 37 architecture settings, stored as option
% numbers (e.g. xlen 0 = 32-bit, 1 = 64-bit, decoded from the RTL).
%
% QUESTION: does the same method (boosted trees, split by processor, naive
% baseline) work on a second, very different processor family?
% Also: how much data would it need? (learning curve)
%
% Run: VexiiRiscv_PPA_Data.csv in the same folder, press Run (1-2 minutes).
% Outputs: printed tables, vexii_learning_curve.png, vexii_pred_vs_actual.png
clc; clear; close all;
here = fileparts(mfilename('fullpath'));          % run from this script's folder
if isfile(fullfile(here, 'RocketChip_PPA_Data.csv')), cd(here); end

%% 1. LOAD + CLEAN
T = readtable('VexiiRiscv_PPA_Data.csv', 'VariableNamingRule', 'preserve');
names = T.Properties.VariableNames;
feats = names(find(strcmp(names, 'xlen')):end);           % the 37 settings
tA = 'chipfinish_Cell_Area'; tP = 'chipfinish_Typical_Power'; tW = 'chipfinish_Typical_WNS';
T = T(~any(ismissing(T(:, {tA, tP, tW})), 2), :);
T.Design = string(T.Design);
T.F = str2double(erase(string(T.Frequency), 'MHz'));
fprintf('%d layouts of %d processors, %d settings each\n', height(T), numel(unique(T.Design)), numel(feats));
X = [T{:, feats}, log10(T.F)];

%% 2. SPLIT BY PROCESSOR: 150 train / 50 never seen
designs = unique(T.Design);
rng(1);
testDesigns = designs(randperm(numel(designs), 50));
isTest = ismember(T.Design, testDesigns);

%% 3. TRAIN + TEST: naive baseline vs boosted trees vs random forest vs neural net
tgt = {tA, tP, tW}; tNames = {'Area', 'Power', 'WNS'}; isLog = [true true false];
results = table();
for k = 1:3
    y = T.(tgt{k}); if isLog(k), y = log10(y); end
    Xtr = X(~isTest, :); ytr = y(~isTest); Xte = X(isTest, :); Fte = T.F(isTest);
    [gf, fv] = findgroups(T.F(~isTest)); fm = splitapply(@mean, ytr, gf);
    [~, loc] = ismember(Fte, fv); pNaive = fm(loc);
    gbt = fitrensemble(Xtr, ytr, 'Method', 'LSBoost', 'NumLearningCycles', 300, ...
                       'LearnRate', 0.1, 'Learners', templateTree('MaxNumSplits', 20));
    rf  = TreeBagger(300, Xtr, ytr, 'Method', 'regression', 'NumPredictorsToSample', 'all');
    mu = mean(ytr); sd = std(ytr);
    nn  = fitrnet(Xtr, (ytr - mu)/sd, 'Standardize', true, 'LayerSizes', [32 16], 'IterationLimit', 2000);
    P = {pNaive, predict(rf, Xte), predict(gbt, Xte), predict(nn, Xte)*sd + mu};
    mN = {'Naive (freq mean)', 'Random Forest', 'Boosted Trees', 'Neural Net'};
    for j = 1:4
        [mae, mape, r2, r2w] = cp_metrics(y(isTest), P{j}, Fte, isLog(k));
        results = [results; table(string(tNames{k}), string(mN{j}), mae, mape, r2, r2w, ...
            'VariableNames', {'Target','Model','MAE','MAPE_pct','R2','R2_withinFreq'})]; %#ok<AGROW>
    end
    if k <= 2, best.(tNames{k}) = struct('y', y(isTest), 'p', P{3}, 'f', Fte); end
end
fprintf('\n=== VexiiRiscv: 50 UNSEEN processors ===\n'); disp(results);

%% 4. LEARNING CURVE: does more data help? (boosted trees, area and power)
trainD = setdiff(designs, testDesigns);
sizes = [25 50 75 100 125 numel(trainD)];
LC = zeros(numel(sizes), 2); rng(2);
for s = 1:numel(sizes)
    pick = trainD(randperm(numel(trainD), sizes(s)));
    m = ismember(T.Design, pick);
    for k = 1:2
        y = log10(T.(tgt{k}));
        g = fitrensemble(X(m, :), y(m), 'Method', 'LSBoost', 'NumLearningCycles', 300, ...
                         'LearnRate', 0.1, 'Learners', templateTree('MaxNumSplits', 20));
        [~, LC(s, k)] = cp_metrics(y(isTest), predict(g, X(isTest, :)), T.F(isTest), true);
    end
end
fprintf('\n=== Learning curve (test MAPE %%, boosted trees) ===\n');
disp(table(sizes', LC(:, 1), LC(:, 2), 'VariableNames', {'TrainProcessors', 'Area_MAPE', 'Power_MAPE'}));
fig1 = figure('Color', 'w'); plot(sizes, LC, '-o', 'LineWidth', 1.5); grid on;
xlabel('Number of training processors'); ylabel('Test MAPE (%)');
legend({'Area', 'Power'}); title('VexiiRiscv: error falls as more processors are added');
exportgraphics(fig1, 'vexii_learning_curve.png', 'Resolution', 200);

%% 5. PREDICTED vs ACTUAL (boosted trees, unseen processors)
fig2 = figure('Color', 'w', 'Position', [100 100 800 360]);
for k = 1:2
    subplot(1, 2, k);
    yt = 10.^best.(tNames{k}).y; pp = 10.^best.(tNames{k}).p;
    scatter(yt, pp, 14, log10(best.(tNames{k}).f), 'filled'); hold on;
    l = [min([yt; pp]) max([yt; pp])]; plot(l, l, 'r--'); hold off;
    set(gca, 'XScale', 'log', 'YScale', 'log'); grid on; axis square;
    xlabel('Actual'); ylabel('Predicted'); title(['VexiiRiscv ' tNames{k} ' (boosted trees)']);
end
exportgraphics(fig2, 'vexii_pred_vs_actual.png', 'Resolution', 200);

%% helper
function [mae, mape, r2, r2w] = cp_metrics(yt, yp, f, isLog)
if isLog, yt = 10.^yt; yp = 10.^yp; end
mae  = mean(abs(yt - yp));
mape = 100 * mean(abs(yt - yp) ./ abs(yt));
r2   = 1 - sum((yt - yp).^2) / sum((yt - mean(yt)).^2);
g = findgroups(f); gm = splitapply(@mean, yt, g);
r2w  = 1 - sum((yt - yp).^2) / sum((yt - gm(g)).^2);
end
