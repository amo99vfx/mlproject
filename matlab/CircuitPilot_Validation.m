%% CircuitPilot AI - TESTING AND VALIDATION
% Four tests that show how far the models can be trusted:
%   A. Repeated test: 5 different random splits (seeds 1-5), 50 unseen
%      processors each time -> error reported as mean +- std, not one lucky split
%   B. Grouped 5-fold cross-validation: every processor is tested exactly once,
%      always with all its layouts held out together
%   C. Unseen clock (limitation test): train on 100/800/1600 MHz, test at 4000 MHz
%   D. Module 1 pass/fail classifier: accuracy, precision, recall, F1, AUC,
%      confusion matrix, against an "always FAIL" baseline
%
% Data (same folder): RocketChip_PPA_Data.csv, VexiiRiscv_PPA_Data.csv,
%                     sweep_results_backup.csv
% Needs: Statistics and Machine Learning Toolbox. Time: about 5-10 minutes.
% Outputs: val_seeds.csv, val_groupcv.csv, val_groupcv.png, val_clock.csv,
%          val_classifier.png
clc; clear; close all;
here = fileparts(mfilename('fullpath'));          % run from this script's folder
if isfile(fullfile(here, 'RocketChip_PPA_Data.csv')), cd(here); end

%% 0. LOAD THE TWO PROCESSOR FAMILIES
D = struct();
T = readtable('RocketChip_PPA_Data.csv', 'VariableNamingRule', 'preserve');
arch = {'nRAS','nBTBEntries','nBHTEntries','nICacheSets','nICacheWays', ...
        'nICacheTLBWays','MulDivUnroll','useVM','nDCacheSets','nDCacheWays', ...
        'nDCacheTLBWays','nMSHRs'};
tA = 'chipfinish_Total_Area'; tP = 'chipfinish_Typical_Total_Power(nW)';
T = T(~any(ismissing(T(:, {tA, tP})), 2), :);
D(1).name = "RocketChip"; D(1).X = [T{:, arch}, log10(T.Frequency)];
D(1).A = T.(tA); D(1).P = T.(tP); D(1).F = T.Frequency; D(1).G = string(T.Design);

T = readtable('VexiiRiscv_PPA_Data.csv', 'VariableNamingRule', 'preserve');
vn = T.Properties.VariableNames; feats = vn(find(strcmp(vn, 'xlen')):end);
tA = 'chipfinish_Cell_Area'; tP = 'chipfinish_Typical_Power';
T = T(~any(ismissing(T(:, {tA, tP})), 2), :);
F = str2double(erase(string(T.Frequency), 'MHz'));
D(2).name = "VexiiRiscv"; D(2).X = [T{:, feats}, log10(F)];
D(2).A = T.(tA); D(2).P = T.(tP); D(2).F = F; D(2).G = string(T.Design);
tg = ["Area", "Power"];

%% A. REPEATED TEST: 5 SEEDS x 50 UNSEEN PROCESSORS
fprintf('\n===== A. Repeated test: 5 random splits, 50 unseen processors each =====\n');
seeds = 1:5; R = [];
for d = 1:2
    designs = unique(D(d).G);
    for k = 1:2
        y = log10(D(d).A); if k == 2, y = log10(D(d).P); end
        for s = seeds
            rng(s); testD = designs(randperm(numel(designs), 50));
            te = ismember(D(d).G, testD); tr = ~te;
            Xtr = D(d).X(tr, :); Xte = D(d).X(te, :);
            [gf, fv] = findgroups(D(d).F(tr)); fm = splitapply(@mean, y(tr), gf);
            [~, loc] = ismember(D(d).F(te), fv); pN = fm(loc);
            pG = predict(gbt(Xtr, y(tr)), Xte);
            rf = TreeBagger(200, Xtr, y(tr), 'Method', 'regression');
            pR = predict(rf, Xte);
            R = [R; d k s mape(y(te), pN) mape(y(te), pR) mape(y(te), pG) ...
                 r2w(y(te), pG, D(d).F(te))]; %#ok<AGROW>
        end
    end
end
S = table();
for d = 1:2
    for k = 1:2
        r = R(R(:, 1) == d & R(:, 2) == k, :);
        S = [S; table(D(d).name, tg(k), ...
            fmt(r(:, 4)), fmt(r(:, 5)), fmt(r(:, 6)), fmt(r(:, 7)), ...
            'VariableNames', {'Dataset', 'Target', 'Naive_MAPE', 'RandomForest_MAPE', ...
                              'BoostedTrees_MAPE', 'BoostedTrees_R2_withinClock'})]; %#ok<AGROW>
    end
end
disp(S); writetable(S, 'val_seeds.csv');
fprintf('(values are mean +- std over seeds %d-%d)\n', seeds(1), seeds(end));

%% B. GROUPED 5-FOLD CROSS-VALIDATION (every processor tested once)
fprintf('\n===== B. Grouped 5-fold cross-validation (boosted trees) =====\n');
CV = table(); figB = figure('Color', 'w', 'Position', [80 80 900 700]); sp = 0;
for d = 1:2
    [gid, gnames] = findgroups(D(d).G); %#ok<ASGLU>
    rng(11); fold = mod(randperm(max(gid)), 5) + 1; fold = fold(gid)';
    for k = 1:2
        y = log10(D(d).A); if k == 2, y = log10(D(d).P); end
        p = nan(size(y)); fm = zeros(1, 5);
        for f = 1:5
            te = fold == f;
            p(te) = predict(gbt(D(d).X(~te, :), y(~te)), D(d).X(te, :));
            fm(f) = mape(y(te), p(te));
        end
        CV = [CV; table(D(d).name, tg(k), round(mape(y, p), 2), ...
            string(sprintf('%.1f - %.1f', min(fm), max(fm))), round(r2w(y, p, D(d).F), 3), ...
            'VariableNames', {'Dataset', 'Target', 'CV_MAPE', 'Fold_range', 'R2_withinClock'})]; %#ok<AGROW>
        sp = sp + 1; subplot(2, 2, sp);
        scatter(10.^y, 10.^p, 10, log10(D(d).F), 'filled'); hold on;
        l = [min(10.^[y; p]) max(10.^[y; p])]; plot(l, l, 'r--'); hold off;
        set(gca, 'XScale', 'log', 'YScale', 'log'); axis square; grid on;
        xlabel('Measured'); ylabel('Predicted (never seen)');
        title(sprintf('%s %s: CV MAPE %.1f%%', D(d).name, tg(k), mape(y, p)));
    end
end
disp(CV); writetable(CV, 'val_groupcv.csv');
exportgraphics(figB, 'val_groupcv.png', 'Resolution', 200);

%% C. UNSEEN CLOCK (limitation test, RocketChip)
fprintf('\n===== C. Unseen clock: train 100/800/1600 MHz, test 4000 MHz (RocketChip) =====\n');
tr = D(1).F < 4000; te = D(1).F == 4000;
ya = log10(D(1).A); yp = log10(D(1).P);
mA = gbt(D(1).X(tr, :), ya(tr)); mP = gbt(D(1).X(tr, :), yp(tr));
Xte = D(1).X(te, :); X16 = Xte; X16(:, end) = log10(1600);
pA = predict(mA, Xte);
pP_direct = predict(mP, Xte);                                  % trees asked directly
pP_scaled = predict(mP, X16) + log10(4000/1600);               % 1600 MHz value x (f ratio)
C = table(["Area"; "Power (trees directly)"; "Power (trees at 1600 MHz x 4000/1600)"], ...
    round([mape(ya(te), pA); mape(yp(te), pP_direct); mape(yp(te), pP_scaled)], 2), ...
    'VariableNames', {'Prediction', 'MAPE_pct_at_4000MHz'});
disp(C); writetable(C, 'val_clock.csv');
fprintf(['Trees cannot extrapolate beyond the clocks they were trained on; area does not\n' ...
         'depend on clock, so it still works. Scaling with frequency (dynamic power ~ f)\n' ...
         'shows how much physics helps. Lesson: only use the models inside 100-1600 MHz.\n']);

%% D. MODULE 1: PASS/FAIL CLASSIFIER (stratified 5-fold CV)
fprintf('\n===== D. Module 1 pass/fail classifier (5-fold CV) =====\n');
M = readtable('sweep_results_backup.csv', 'TreatAsMissing', {'N/A', 'NA'}, 'TextType', 'string');
[~, ia] = unique(M.tag, 'last'); M = M(sort(ia), :);           % one row per run tag
M = M(~isnan(M.core_area_um2) & M.core_area_um2 ~= -1, :);     % drop empty runs
M.design = categorical(M.design);
Xc = [double(M.design), M.clock_period, M.core_util, M.density, M.synth_strategy];
yc = categorical(M.status == "PASS", [true false], {'PASS', 'FAIL'});
cvp = cvpartition(yc, 'KFold', 5);                              % stratified
pred = categorical(repmat({'FAIL'}, numel(yc), 1), {'PASS', 'FAIL'}); score = zeros(numel(yc), 1);
for f = 1:5
    trI = training(cvp, f); teI = test(cvp, f);
    rng(f);
    cm = TreeBagger(200, Xc(trI, :), yc(trI), 'Method', 'classification', ...
                    'CategoricalPredictors', 1);
    [lab, sc] = predict(cm, Xc(teI, :));
    pred(teI) = categorical(lab, {'PASS', 'FAIL'});
    score(teI) = sc(:, strcmp(cm.ClassNames, 'PASS'));
end
designs1 = categories(M.design);
Q = table();
for g = [{'ALL'}; designs1(:)]'
    if strcmp(g{1}, 'ALL'), m = true(size(yc)); else, m = M.design == g{1}; end
    [acc, pre, rec, f1] = clsMetrics(yc(m), pred(m));
    base = mean(yc(m) == 'FAIL') * 100;                         % "always FAIL" accuracy
    Q = [Q; table(string(g{1}), sum(m), sum(yc(m) == 'PASS'), round(base, 1), ...
        round(acc, 1), round(pre, 1), round(rec, 1), round(f1, 1), ...
        'VariableNames', {'Design', 'Runs', 'PASS_runs', 'AlwaysFAIL_acc', ...
                          'Accuracy', 'Precision', 'Recall', 'F1'})]; %#ok<AGROW>
end
[~, ~, ~, auc] = perfcurve(yc, score, 'PASS');
disp(Q); fprintf('ROC AUC (all designs): %.3f\n', auc);
fprintf(['Note: "always FAIL" is a strong accuracy baseline when PASS is rare (picorv32),\n' ...
         'so precision, recall and F1 for PASS are the metrics that matter.\n']);
writetable(Q, 'val_classifier.csv');
figD = figure('Color', 'w', 'Position', [100 100 520 440]);
confusionchart(yc, pred, 'RowSummary', 'row-normalized', 'ColumnSummary', 'column-normalized');
title(sprintf('Module 1 pass/fail, 5-fold CV (AUC %.3f)', auc));
exportgraphics(figD, 'val_classifier.png', 'Resolution', 200);

fprintf('\nSaved: val_seeds.csv, val_groupcv.csv/.png, val_clock.csv, val_classifier.csv/.png\n');

%% ---------------- helpers ----------------
function m = gbt(X, y)
m = fitrensemble(X, y, 'Method', 'LSBoost', 'NumLearningCycles', 300, ...
                 'LearnRate', 0.1, 'Learners', templateTree('MaxNumSplits', 20));
end

function e = mape(yt, yp)              % inputs are log10 values
e = 100 * mean(abs(10.^yt - 10.^yp) ./ 10.^yt);
end

function r = r2w(yt, yp, f)            % R^2 after removing each clock's mean
yt = 10.^yt; yp = 10.^yp;
g = findgroups(f); gm = splitapply(@mean, yt, g);
r = 1 - sum((yt - yp).^2) / sum((yt - gm(g)).^2);
end

function s = fmt(v)
s = string(sprintf('%.2f +- %.2f', mean(v), std(v)));
end

function [acc, pre, rec, f1] = clsMetrics(yt, yp)
tp = sum(yt == 'PASS' & yp == 'PASS'); fp = sum(yt == 'FAIL' & yp == 'PASS');
fn = sum(yt == 'PASS' & yp == 'FAIL');
acc = 100 * mean(yt == yp);
pre = 100 * tp / max(tp + fp, 1); rec = 100 * tp / max(tp + fn, 1);
f1 = 2 * pre * rec / max(pre + rec, eps);
end
