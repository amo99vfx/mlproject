%% CircuitPilot AI - export the MATLAB-trained processor models for the web app
% MATLAB is the backend: this script trains the boosted-tree models on the
% 797 real RocketChip layouts and exports every tree to processor_models.json.
% The web app's "Processor Designer" tab runs these exact MATLAB-trained trees
% in the browser, so any requirement gets an instant answer, and a self-test
% in the app checks that the browser reproduces MATLAB's predictions.
%
% Run: RocketChip_PPA_Data.csv in this folder, press Run (about 1 minute).
% Output: processor_models.json (written into ./webapp if that folder exists).
% Then upload processor_models.json (and processor_designs.json from
% CircuitPilot_ProcessorDesigner.m, if you have it) to the GitHub repository
% next to index.html.
clc; clear;
here = fileparts(mfilename('fullpath'));          % run from this script's folder
if isfile(fullfile(here, 'RocketChip_PPA_Data.csv')), cd(here); end

%% 1. DATA
T = readtable('RocketChip_PPA_Data.csv', 'VariableNamingRule', 'preserve');
arch = {'nRAS','nBTBEntries','nBHTEntries','nICacheSets','nICacheWays', ...
        'nICacheTLBWays','MulDivUnroll','useVM','nDCacheSets','nDCacheWays', ...
        'nDCacheTLBWays','nMSHRs'};
tA = 'chipfinish_Total_Area';
tP = 'chipfinish_Typical_Total_Power(nW)';
tW = 'chipfinish_FUNC_Typical_(Setup)_WNS';
T = T(~any(ismissing(T(:, {tA, tP, tW})), 2), :);
T.Design = string(T.Design);
X  = [T{:, arch}, log10(T.Frequency)];
FR = [100 800 1600 4000];

%% 2. TRAIN (same models and settings as the Processor Designer)
mA = fitPPA(X, T.(tA));
mP = fitPPA(X, log10(T.(tP)));
fprintf('Trained on %d layouts of %d processors\n', height(T), numel(unique(T.Design)));

%% 3. EXPORT THE TREES
J.tool    = ['MATLAB ' version];
J.created = char(datetime('now', 'Format', 'yyyy-MM-dd HH:mm'));
J.arch    = arch;
J.vals    = cellfun(@(c) unique(T.(c))', arch, 'UniformOutput', false);
J.freqs   = FR;
J.models.area  = exportEnsemble(mA, X);  J.models.area.log  = false;
J.models.power = exportEnsemble(mP, X);  J.models.power.log = true;   % log10(nW)
fprintf('Exported %d + %d trees (max reconstruction error: area %.3g, log-power %.3g)\n', ...
    numel(J.models.area.trees), numel(J.models.power.trees), J.models.area.maxErr, J.models.power.maxErr);

%% 4. REAL PROCESSORS (measured results at every clock) + timing share
[~, ia] = unique(T.Design, 'stable');
names = T.Design(ia);
R.names = cellstr(names);
R.P = T{ia, arch};
R.A = nan(numel(ia), 4); R.W = R.A; R.WNS = R.A;
for i = 1:numel(ia)
    for k = 1:4
        r = T(T.Design == names(i) & T.Frequency == FR(k), :);
        if ~isempty(r)
            R.A(i, k) = r.(tA)(1); R.W(i, k) = r.(tP)(1) / 1e6; R.WNS(i, k) = r.(tW)(1);
        end
    end
end
J.real = R;
J.pTiming = arrayfun(@(f) mean(T.(tW)(T.Frequency == f) >= 0), FR);

%% 5. SELF-TEST VECTORS: the app must reproduce these MATLAB predictions
rng(5); s = randperm(height(T), 25);
J.selftest.X = X(s, :);
J.selftest.area = predict(mA, X(s, :));
J.selftest.power_mW = 10.^predict(mP, X(s, :)) / 1e6;

%% 6. WRITE
outDir = '.'; if isfolder('webapp'), outDir = 'webapp'; end
if isfile(fullfile('..', 'index.html')), outDir = '..'; end   % inside the GitHub repo: write next to the web app
fn = fullfile(outDir, 'processor_models.json');
fid = fopen(fn, 'w'); fprintf(fid, '%s', jsonencode(J)); fclose(fid);
d = dir(fn);
fprintf('Saved %s (%.0f KB). Upload it next to index.html.\n', fn, d.bytes/1024);

%% ---------------- helpers ----------------
function m = fitPPA(X, y)
m = fitrensemble(X, y, 'Method', 'LSBoost', 'NumLearningCycles', 300, ...
                 'LearnRate', 0.1, 'Learners', templateTree('MaxNumSplits', 20));
end

function E = exportEnsemble(m, X)
% Every tree as arrays: f = split feature (1-based), c = cut point,
% l/r = child node (1-based), v = node value, b = 1 for a split node.
% Prediction = a + b * sum(w_t * tree_t(x)); a and b are fitted against
% MATLAB's own predict() so the export matches MATLAB exactly.
nT = numel(m.Trained); w = m.TrainedWeights(:)';
trees = cell(1, nT); S = zeros(size(X, 1), 1);
for t = 1:nT
    tr  = m.Trained{t};
    isB = tr.IsBranchNode(:)';
    f   = zeros(1, numel(isB));
    cp  = tr.CutPredictor;
    for k = find(isB)
        f(k) = str2double(erase(cp{k}, 'x'));
    end
    c = tr.CutPoint(:)'; c(~isB) = 0;
    trees{t} = struct('f', f, 'c', c, 'l', tr.Children(:, 1)', 'r', tr.Children(:, 2)', ...
                      'v', tr.NodeMean(:)', 'b', double(isB));
    S = S + w(t) * evalTree(trees{t}, X);
end
yp = predict(m, X);
ab = [ones(size(S)) S] \ yp;
E.trees = trees; E.w = w; E.a = ab(1); E.b = ab(2);
E.maxErr = max(abs(yp - (ab(1) + ab(2) * S)));
end

function y = evalTree(t, X)
y = zeros(size(X, 1), 1);
for i = 1:size(X, 1)
    n = 1;
    while t.b(n) == 1
        if X(i, t.f(n)) < t.c(n), n = t.l(n); else, n = t.r(n); end
    end
    y(i) = t.v(n);
end
end
