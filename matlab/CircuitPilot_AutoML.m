%% CircuitPilot AI - AutoML check (fitrauto) on both processor families
% QUESTION: is boosted trees really the best model, or did we miss a better one?
% MATLAB's fitrauto tries many model types (trees, ensembles, Gaussian process,
% SVM, kernel, linear, neural net) and tunes each with Bayesian optimisation.
% It only ever sees the TRAINING processors; the 50 test processors stay hidden
% (same split as before: rng(1)). Then everything is scored on those 50.
%
% Data (same folder): RocketChip_PPA_Data.csv, VexiiRiscv_PPA_Data.csv
% Needs: Statistics and Machine Learning Toolbox (no Deep Learning Toolbox).
% Time: about 4 runs x up to 5 minutes (set MAXTIME lower to go faster).
% Outputs: automl_results.csv, automl_compare.png, automl_models.mat
clc; clear; close all;

MAXEVALS = 40;    % models AutoML may try per run
MAXTIME  = 300;   % seconds per run (4 runs: 2 datasets x area/power)

%% 1. LOAD BOTH DATASETS
D = struct();
here = fileparts(mfilename('fullpath'));          % run from this script's folder
if isfile(fullfile(here, 'RocketChip_PPA_Data.csv')), cd(here); end
scriptDir = pwd;

% --- RocketChip ---
T = readtable(fullfile(scriptDir, 'RocketChip_PPA_Data.csv'), 'VariableNamingRule', 'preserve');
arch = {'nRAS','nBTBEntries','nBHTEntries','nICacheSets','nICacheWays', ...
        'nICacheTLBWays','MulDivUnroll','useVM','nDCacheSets','nDCacheWays', ...
        'nDCacheTLBWays','nMSHRs'};
tA = 'chipfinish_Total_Area'; tP = 'chipfinish_Typical_Total_Power(nW)';
T = T(~any(ismissing(T(:, {tA, tP})), 2), :);
D(1).name = "RocketChip"; D(1).X = [T{:, arch}, log10(T.Frequency)];
D(1).A = T.(tA); D(1).P = T.(tP); D(1).F = T.Frequency; D(1).G = string(T.Design);

% --- VexiiRiscv ---
T = readtable(fullfile(scriptDir, 'VexiiRiscv_PPA_Data.csv'), 'VariableNamingRule', 'preserve');
vn = T.Properties.VariableNames; feats = vn(find(strcmp(vn, 'xlen')):end);
tA = 'chipfinish_Cell_Area'; tP = 'chipfinish_Typical_Power';
T = T(~any(ismissing(T(:, {tA, tP})), 2), :);
F = str2double(erase(string(T.Frequency), 'MHz'));
D(2).name = "VexiiRiscv"; D(2).X = [T{:, feats}, log10(F)];
D(2).A = T.(tA); D(2).P = T.(tP); D(2).F = F; D(2).G = string(T.Design);

%% 2. RUN: naive vs boosted trees (ours) vs AutoML winner, on 50 unseen processors
results = table(); models = struct(); bars = []; labels = strings(0);
for d = 1:2
    designs = unique(D(d).G);
    rng(1); testD = designs(randperm(numel(designs), 50));
    te = ismember(D(d).G, testD); tr = ~te;
    fprintf('\n##### %s: %d train / 50 test processors (%d / %d layouts)\n', ...
        D(d).name, numel(designs) - 50, sum(tr), sum(te));
    tg = {'Area', 'Power'}; Y = {log10(D(d).A), log10(D(d).P)};
    for k = 1:2
        y = Y{k}; Xtr = D(d).X(tr, :); ytr = y(tr); Xte = D(d).X(te, :);

        % naive baseline: mean of the training layouts at the same clock
        [gf, fv] = findgroups(D(d).F(tr)); fm = splitapply(@mean, ytr, gf);
        [~, loc] = ismember(D(d).F(te), fv); pNaive = fm(loc);

        % our model: boosted trees, fixed settings
        gbt = fitrensemble(Xtr, ytr, 'Method', 'LSBoost', 'NumLearningCycles', 300, ...
                           'LearnRate', 0.1, 'Learners', templateTree('MaxNumSplits', 20));

        % AutoML: inner validation also split by processor where MATLAB allows it
        opts = struct('MaxObjectiveEvaluations', MAXEVALS, 'MaxTime', MAXTIME, ...
                      'ShowPlots', false, 'Verbose', 1, 'Repartition', false);
        cvNote = "grouped by processor";
        try
            opts.CVPartition = cvpartition(D(d).G(tr), 'KFold', 5, ...
                                           'GroupingVariables', D(d).G(tr)); %#ok<*STRNU>
        catch
            try
                opts.CVPartition = groupedKFold(D(d).G(tr), 5);
            catch
                opts.KFold = 5; cvNote = "row-wise 5-fold (older MATLAB)";
            end
        end
        fprintf('\n--- %s %s: fitrauto, inner CV %s ---\n', D(d).name, tg{k}, cvNote);
        tic;
        [am, opt] = fitrauto(Xtr, ytr, 'Learners', 'all', ...
                             'HyperparameterOptimizationOptions', opts);
        tAuto = toc;
        pAuto = predict(am, Xte);
        winner = string(class(am));

        P = {pNaive, predict(gbt, Xte), pAuto};
        mN = ["Naive (clock mean)", "Boosted Trees (ours)", "AutoML: " + winner];
        mp = zeros(1, 3);
        for j = 1:3
            [mae, mp(j), r2] = cp_metrics(y(te), P{j}, true);
            results = [results; table(D(d).name, string(tg{k}), mN(j), mae, mp(j), r2, ...
                'VariableNames', {'Dataset','Target','Model','MAE','MAPE_pct','R2'})]; %#ok<AGROW>
        end
        bars = [bars; mp]; labels(end+1) = D(d).name + " " + tg{k}; %#ok<AGROW>
        models.(char(D(d).name + "_" + tg{k})) = struct('automl', am, 'gbt', gbt, ...
            'winner', winner, 'seconds', tAuto, 'cv', cvNote);

        % what AutoML tried: best validation score for each model type
        try
            xt = opt.XTrace; xt.Objective = opt.ObjectiveTrace;
            s = groupsummary(xt(:, {'Learner', 'Objective'}), 'Learner', 'min', 'Objective');
            s = sortrows(s, 'min_Objective'); disp(s(:, {'Learner', 'GroupCount', 'min_Objective'}));
        catch
        end
    end
end

%% 3. REPORT
fprintf('\n===== TEST ON 50 UNSEEN PROCESSORS PER FAMILY =====\n'); disp(results);
writetable(results, fullfile(scriptDir, 'automl_results.csv'));
save(fullfile(scriptDir, 'automl_models.mat'), 'models', 'results');

fig = figure('Color', 'w', 'Position', [100 100 820 380]);
b = bar(categorical(labels, labels), bars); grid on;
ylabel('Test MAPE (%)  - lower is better');
legend({'Naive (clock mean)', 'Boosted Trees (ours)', 'AutoML winner'}, 'Location', 'northwest');
title('Did AutoML find a better model? 50 unseen processors per family');
for j = 1:3
    xtips = b(j).XEndPoints; text(xtips, b(j).YEndPoints, compose('%.1f', bars(:, j)), ...
        'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom', 'FontSize', 8);
end
exportgraphics(fig, fullfile(scriptDir, 'automl_compare.png'), 'Resolution', 200);
fprintf('Saved automl_results.csv, automl_compare.png, automl_models.mat\n');

%% ---------------- helpers ----------------
function [mae, mape, r2] = cp_metrics(yt, yp, isLog)
if isLog, yt = 10.^yt; yp = 10.^yp; end
mae  = mean(abs(yt - yp));
mape = 100 * mean(abs(yt - yp) ./ abs(yt));
r2   = 1 - sum((yt - yp).^2) / sum((yt - mean(yt)).^2);
end

function c = groupedKFold(g, k)
% Fallback when cvpartition has no grouping option: each fold holds out
% whole processors (all their layouts together).
[~, ~, gi] = unique(g); n = max(gi);
rng(3); fold = mod(randperm(n), k) + 1;
c = cvpartition('CustomPartition', fold(gi)');   % R2024b+ syntax
end
