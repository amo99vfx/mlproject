%% CircuitPilot AI - Processor Designer: real data -> a NEW processor design
% Learns from 800 real RocketChip layouts (OpenPPA-Arch, MIT licence) how the
% 12 architecture settings decide chip area and power. For three industry
% use-case profiles it then searches every valid combination of settings
% (up to 3,456,000) and proposes ONE NEW processor (not in the dataset) per
% profile, predicted to beat the best real processor that meets the same
% requirements.
%
% Tests (no chip build needed):
%  A. BLIND TEST  - hide the best real processors of each profile, train
%                   without them, check how well they are predicted.
%  B. NEIGHBOUR CHECK - compare each new design with the closest real ones.
%
% Run: RocketChip_PPA_Data.csv in the same folder, press Run (2-4 minutes).
% Outputs: printed results, designer_results.csv, designer_compare.png,
%          designer_blind.png, processor_designs.json
clc; clear; close all;
here = fileparts(mfilename('fullpath'));          % run from this script's folder
if isfile(fullfile(here, 'RocketChip_PPA_Data.csv')), cd(here); end

%% 0. USE-CASE PROFILES (industry segments)  <-- edit if you like
prof = struct( ...
  'name',   {'IoT sensor node', 'Linux edge device', 'High-performance core'}, ...
  'freq',   {100, 800, 1600}, ...          % clock (MHz)
  'minI',   {2, 8, 16}, ...                % minimum I-cache (KB)
  'minD',   {2, 8, 16}, ...                % minimum D-cache (KB)
  'vm',     {0, 1, 1}, ...                 % virtual memory required (MMU, Linux)
  'minBTB', {0, 28, 28}, ...               % minimum branch target buffer entries
  'minBHT', {0, 0, 512}, ...               % minimum branch history table entries
  'goal',   {'power', 'balanced', 'capability'});
% goal: 'power' = lowest power, 'balanced' = area + power,
%       'capability' = biggest caches / predictors first, then cheapest

%% 1. LOAD + CLEAN
T = readtable('RocketChip_PPA_Data.csv', 'VariableNamingRule', 'preserve');
arch = {'nRAS','nBTBEntries','nBHTEntries','nICacheSets','nICacheWays', ...
        'nICacheTLBWays','MulDivUnroll','useVM','nDCacheSets','nDCacheWays', ...
        'nDCacheTLBWays','nMSHRs'};
tA = 'chipfinish_Total_Area';
tP = 'chipfinish_Typical_Total_Power(nW)';
tW = 'chipfinish_FUNC_Typical_(Setup)_WNS';
T = T(~any(ismissing(T(:, {tA, tP, tW})), 2), :);
T.Design = string(T.Design);
fprintf('Real data: %d layouts of %d processors\n', height(T), numel(unique(T.Design)));

vals = cellfun(@(c) unique(T.(c))', arch, 'UniformOutput', false);
cnt  = cellfun(@numel, vals);
N    = prod(cnt);
fprintf('Design space: %s possible processors (only %d built for real)\n', ...
    num2str(N, '%d'), numel(unique(T.Design)));
[~, ia] = unique(T.Design, 'stable');
EP = T{ia, arch};  EN = T.Design(ia);           % existing processors

%% 2. FINAL MODELS ON ALL REAL DATA (boosted trees, same as Module 2)
Xall = [T{:, arch}, log10(T.Frequency)];
mA = fitPPA(Xall, T.(tA));
mP = fitPPA(Xall, log10(T.(tP)));

R = struct([]);
for k = 1:numel(prof)
    r = prof(k);
    fprintf('\n================ %s ================\n', r.name);
    fprintf('Requirements: %d MHz, I$ >= %d KB, D$ >= %d KB, VM >= %d, BTB >= %d, BHT >= %d, goal = %s\n', ...
        r.freq, r.minI, r.minD, r.vm, r.minBTB, r.minBHT, r.goal);

    % --- real processors that meet the requirements at this clock
    D  = T(T.Frequency == r.freq, :);
    pTim = mean(D.(tW) >= 0);
    E  = D(meetsReq(D{:, arch}, r), :);
    if isempty(E), error('No real processor meets the "%s" requirements - relax them.', r.name); end
    EA = E.(tA);  EW = E.(tP) / 1e6;  EC = capab(E{:, arch});
    Aref = min(EA);  Wref = min(EW);
    ES = scoreFn(EA, EW, EC, r.goal, Aref, Wref);
    [ES, o] = sort(ES);  E = E(o, :);  EA = EA(o);  EW = EW(o);  EC = EC(o);
    fprintf('Real processors meeting the requirements: %d of %d.  Timing met at %d MHz: %.1f %%\n', ...
        height(E), height(D), r.freq, 100*pTim);
    fprintf('Best REAL processor: %s  area %.0f um^2, power %.2f mW, capability %.2f\n', ...
        E.Design(1), EA(1), EW(1), EC(1));

    % --- A. BLIND TEST: hide the best real ones, train without them
    kh = min(10, floor(height(E)/2));
    eA = []; eW = []; hA = []; hW = [];
    if kh >= 1
        hid = E.Design(1:kh);
        Tr  = T(~ismember(T.Design, hid), :);
        Xtr = [Tr{:, arch}, log10(Tr.Frequency)];
        bA  = fitPPA(Xtr, Tr.(tA));
        bP  = fitPPA(Xtr, log10(Tr.(tP)));
        Xh  = [E{1:kh, arch}, log10(r.freq) * ones(kh, 1)];
        hA  = predict(bA, Xh);  hW = 10.^predict(bP, Xh) / 1e6;
        eA  = 100 * abs(hA - EA(1:kh)) ./ EA(1:kh);
        eW  = 100 * abs(hW - EW(1:kh)) ./ EW(1:kh);
        fprintf('BLIND TEST (best %d real processors hidden from training):\n', kh);
        fprintf('   area error  mean %.2f %%, max %.2f %%\n', mean(eA), max(eA));
        fprintf('   power error mean %.2f %%, max %.2f %%\n', mean(eW), max(eW));
    end

    % --- search the whole design space in chunks for the best NEW processor
    best.s = inf; nSearched = 0; chunk = 400000;
    for st = 1:chunk:N
        idx = (st:min(st + chunk - 1, N))';
        sub = cell(1, numel(arch));
        [sub{:}] = ind2sub(cnt, idx);
        P = zeros(numel(idx), numel(arch));
        for c = 1:numel(arch), v = vals{c}; P(:, c) = v(sub{c}); end
        P = P(meetsReq(P, r) & ~ismember(P, EP, 'rows'), :);
        if isempty(P), continue; end
        nSearched = nSearched + size(P, 1);
        Xc = [P, log10(r.freq) * ones(size(P, 1), 1)];
        A = predict(mA, Xc);  W = 10.^predict(mP, Xc) / 1e6;  C = capab(P);
        s = scoreFn(A, W, C, r.goal, Aref, Wref);
        [sm, j] = min(s);
        if sm < best.s
            best = struct('s', sm, 'p', P(j, :), 'A', A(j), 'W', W(j), 'C', C(j));
        end
    end
    fprintf('Searched %d new designs that meet the requirements.\n', nSearched);
    fprintf('NEW PROCESSOR: predicted area %.0f um^2 (%+.1f %% vs best real), power %.2f mW (%+.1f %%), capability %.2f (best real %.2f)\n', ...
        best.A, 100*(best.A - EA(1))/EA(1), best.W, 100*(best.W - EW(1))/EW(1), best.C, EC(1));
    fprintf('   RocketChip settings (ready to build):\n');
    for c = 1:numel(arch), fprintf('      %-15s = %g\n', arch{c}, best.p(c)); end
    fprintf('   I-cache %g KB, D-cache %g KB\n', best.p(4)*best.p(5)*64/1024, best.p(9)*best.p(10)*64/1024);

    % --- B. NEIGHBOUR CHECK: closest real processors
    ham = sum(EP ~= best.p, 2);
    [~, nn] = sort(ham);
    fprintf('NEIGHBOUR CHECK (closest real processors at %d MHz):\n', r.freq);
    nb = strings(0);
    for q = nn(1:3)'
        rr = D(D.Design == EN(q), :);
        dif = strjoin(arch(EP(q, :) ~= best.p), ', ');
        if ~isempty(rr)
            fprintf('   %-15s differs in %d (%s): real area %.0f, power %.2f mW, WNS %.3f ns\n', ...
                EN(q), ham(q), dif, rr.(tA)(1), rr.(tP)(1)/1e6, rr.(tW)(1));
            nb(end+1) = sprintf('%s (%d diff): %.0f um2, %.2f mW, WNS %.3f', EN(q), ham(q), ...
                rr.(tA)(1), rr.(tP)(1)/1e6, rr.(tW)(1)); %#ok<SAGROW>
        end
    end

    R(k).profile = r.name;  R(k).freq = r.freq;  R(k).goal = r.goal;
    R(k).nReal = height(E); R(k).timingPct = 100*pTim;
    R(k).bestReal = char(E.Design(1)); R(k).realArea = EA(1); R(k).realPower = EW(1); R(k).realCap = EC(1);
    R(k).newArea = best.A; R(k).newPower = best.W; R(k).newCap = best.C;
    R(k).areaChangePct = 100*(best.A - EA(1))/EA(1); R(k).powerChangePct = 100*(best.W - EW(1))/EW(1);
    R(k).settings = best.p; R(k).searched = nSearched;
    R(k).blindHidden = kh; R(k).blindAreaErrMean = mean(eA); R(k).blindAreaErrMax = max([eA; NaN]);
    R(k).blindPowerErrMean = mean(eW); R(k).blindPowerErrMax = max([eW; NaN]);
    R(k).blindReal = [EA(1:kh) EW(1:kh)]; R(k).blindPred = [hA hW];
    R(k).neighbours = cellstr(nb);
end

%% 3. SUMMARY TABLE
S = table(string({R.profile})', [R.freq]', [R.nReal]', string({R.bestReal})', ...
    [R.realArea]', [R.newArea]', [R.areaChangePct]', [R.realPower]', [R.newPower]', [R.powerChangePct]', ...
    [R.blindAreaErrMean]', [R.blindPowerErrMean]', ...
    'VariableNames', {'Profile','MHz','RealCandidates','BestReal','RealArea','NewArea','AreaChangePct', ...
                      'RealPower_mW','NewPower_mW','PowerChangePct','BlindAreaErrPct','BlindPowerErrPct'});
fprintf('\n=========================== SUMMARY ===========================\n');
disp(S);
writetable(S, 'designer_results.csv');

%% 4. FIGURES
fig1 = figure('Name', 'New vs best real', 'Color', 'w', 'Position', [100 100 900 380]);
bar(categorical(S.Profile, S.Profile), [S.AreaChangePct S.PowerChangePct]);
yline(0, 'k-'); grid on; ylabel('% change vs best real processor');
legend({'Area', 'Power'}, 'Location', 'southoutside', 'Orientation', 'horizontal');
title('New ML-designed processor vs best real processor (negative = better)');
exportgraphics(fig1, 'designer_compare.png', 'Resolution', 200);

fig2 = figure('Name', 'Blind test', 'Color', 'w', 'Position', [100 100 900 380]);
for k = 1:numel(R)
    if R(k).blindHidden == 0, continue; end
    subplot(1, 2, 1); hold on;
    scatter(R(k).blindReal(:, 1), R(k).blindPred(:, 1), 40, 'filled', 'DisplayName', R(k).profile);
    subplot(1, 2, 2); hold on;
    scatter(R(k).blindReal(:, 2), R(k).blindPred(:, 2), 40, 'filled', 'DisplayName', R(k).profile);
end
labs = {'Area (\mum^2)', 'Power (mW)'};
for s = 1:2
    subplot(1, 2, s); ax = gca; l = [min([ax.XLim ax.YLim]) max([ax.XLim ax.YLim])];
    plot(l, l, 'k--', 'HandleVisibility', 'off'); grid on; axis square;
    xlabel(['Real ' labs{s}]); ylabel(['Predicted ' labs{s}]);
    title(['Blind test: ' labs{s}]); legend('Location', 'northwest');
end
exportgraphics(fig2, 'designer_blind.png', 'Resolution', 200);

%% 5. EXPORT
J.arch = arch; J.results = R;
fid = fopen('processor_designs.json', 'w'); fprintf(fid, '%s', jsonencode(J)); fclose(fid);
if isfile(fullfile('..', 'index.html')), copyfile('processor_designs.json', fullfile('..', 'processor_designs.json')); end
fprintf('\nSaved designer_results.csv, designer_compare.png, designer_blind.png, processor_designs.json\n');

%% ---------------- helpers ----------------
function m = fitPPA(X, y)
m = fitrensemble(X, y, 'Method', 'LSBoost', 'NumLearningCycles', 300, ...
                 'LearnRate', 0.1, 'Learners', templateTree('MaxNumSplits', 20));
end

function ok = meetsReq(P, r)
I = P(:, 4) .* P(:, 5) * 64 / 1024;  D = P(:, 9) .* P(:, 10) * 64 / 1024;
ok = I >= r.minI & D >= r.minD & P(:, 8) >= r.vm & P(:, 2) >= r.minBTB & P(:, 3) >= r.minBHT;
end

function c = capab(P)
% capability proxy 0..1 from cache sizes, branch predictors, RAS, MSHRs, mul/div
I = P(:, 4) .* P(:, 5) * 64 / 1024;  D = P(:, 9) .* P(:, 10) * 64 / 1024;
X  = [log2(I), log2(D), log2(1 + P(:, 2)), log2(1 + P(:, 3)), log2(1 + P(:, 1)), P(:, 12), P(:, 7)];
lo = [1 1 0 0 0 1 4];  hi = [4 4 log2(57) log2(1025) log2(13) 3 8];
c  = mean((X - lo) ./ (hi - lo), 2);
end

function s = scoreFn(A, W, C, goal, Aref, Wref)
switch goal
    case 'power',    s = W / Wref;
    case 'balanced', s = A / Aref + W / Wref;
    otherwise,       s = -C + 0.25 * (A / Aref + W / Wref);   % capability first
end
end
