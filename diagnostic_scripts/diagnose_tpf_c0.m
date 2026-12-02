cd('C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final');
SetupPaths();
S = load('results_clga_v25/platoon_20veh_formal/N20_TPF_NoAttack_FallbackOnly.mat');
P = S.Position; V = S.Velocity; Tq = S.Torque; U = S.U;
se = S.spacing_error; ve = S.velocity_error;
gaps = [S.x0(:) - P(:,1), P(:,1:end-1) - P(:,2:end)];
cr = S.clga_results;
time = S.time;

% 1) First collision
[rCol, cCol] = find(gaps <= 0);
[firstStepCol, idxMin] = min(rCol);
firstVehCol = cCol(idxMin);
[minGapVal, linMin] = min(gaps(:));
[minGapStep, minGapVeh] = ind2sub(size(gaps), linMin);
fprintf('First collision: step=%d (t=%.1fs), veh=%d, gap=%.4f m\n', firstStepCol, time(firstStepCol), firstVehCol, gaps(firstStepCol, firstVehCol));
fprintf('Global min gap : step=%d (t=%.1fs), veh=%d, gap=%.4f m\n', minGapStep, time(minGapStep), minGapVeh, minGapVal);

% 2) First step where spacing error amplifies downstream |e_d(i)| > |e_d(i-1)| with |e_d(i)| > 0.25m
for s = 2:size(P,1)
    edRow = abs(se(s, :));
    ampIdx = find(edRow(3:end) > edRow(2:end-1) & edRow(3:end) > 0.25, 1) + 2;
    if ~isempty(ampIdx)
        fprintf('First >0.25m downstream amplification: step=%d (t=%.1fs), veh=%d | ed(v-1)=%.4f -> ed(v)=%.4f\n', ...
            s, time(s), ampIdx, se(s, ampIdx-1), se(s, ampIdx));
        break
    end
end

% 3) Per-vehicle peak |e_d|, peak |e_v|, first |e_d|>1m, first proj, first safety_int, first proven_empty, first collision
fprintf('\nVeh | Peak|ed| | Peak|ev| | MinGap  | t(proj1) | t(safeInt1) | t(empty1) | t(col1) | nProj | nEmpty\n');
for v = 1:20
    p1 = find(S.terminal_projection_used_history(2:end, v), 1) + 1;
    si1 = find(cr.safety_intervened_hist(2:end, v), 1) + 1;
    em1 = find(cr.safety_status_hist(2:end, v) == "proven_empty", 1) + 1;
    co1 = find(gaps(2:end, v) <= 0, 1) + 1;
    fprintf('%3d | %8.3f | %8.3f | %7.3f | %8s | %11s | %9s | %7s | %5d | %6d\n', ...
        v, max(abs(se(:,v))), max(abs(ve(:,v))), min(gaps(:,v)), ...
        fmt_t(p1, time), fmt_t(si1, time), fmt_t(em1, time), fmt_t(co1, time), ...
        sum(S.terminal_projection_used_history(2:end, v)), sum(cr.safety_status_hist(2:end, v) == "proven_empty"));
end

% 4) Detailed timeline for first colliding vehicle (and its predecessor) around amplification -> proj -> empty -> collision
vT = firstVehCol;
fprintf('\nDetailed trace for Veh %d (and pred Veh %d) from t=2.0s to t=11.5s (every 0.5s + around critical events):\n', vT, vT-1);
stepsShow = unique([21:5:116, max(2, firstStepCol-10):min(size(P,1), firstStepCol+2)]);
fprintf('step  t(s) | gap(m)   ed(m)    v_pred  v_ego   | uCmd      uApp      | proj  safeStatus         safeMode\n');
for s = stepsShow
    fprintf('%4d %5.1f | %7.3f %+7.3f  %6.2f  %6.2f  | %+9.1f %+9.1f | %4d  %-18s %s\n', ...
        s, time(s), gaps(s,vT), se(s,vT), V(s,vT-1), V(s,vT), ...
        cr.uCmd_hist(s,vT), cr.uApplied_hist(s,vT), S.terminal_projection_used_history(s,vT), ...
        char(cr.safety_status_hist(s,vT)), char(cr.safety_mode_hist(s,vT)));
end

% 5) Also check early wave propagation across V3..V12 at t=2.0, 4.0, 6.0, 8.0, 10.0s
fprintf('\nWave growth of spacing_error(t, veh) across vehicles:\n');
for tCheck = [1.5, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0]
    s = round(tCheck / S.Ts) + 1;
    fprintf('t=%4.1fs: V1..V10=%s\n', tCheck, mat2str(se(s, 1:10), 3));
    fprintf('         V11..20=%s\n', mat2str(se(s, 11:20), 3));
end

function str = fmt_t(idx, time)
if isempty(idx)
    str = '-';
else
    str = sprintf('%.1fs', time(idx));
end
end
