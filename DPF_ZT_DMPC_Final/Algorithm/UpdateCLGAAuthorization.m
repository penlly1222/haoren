function [cNext, info] = UpdateCLGAAuthorization(cCurr, qGrad, edgeValid, validCount, gateOpenCount, winOneSidedSign, clgaOpts, trustMeanVec)
% Apply Eq. (39) or the trust heuristic and report the realized update.
if nargin < 8
    trustMeanVec = NaN(size(cCurr));
end
nIn = numel(cCurr);
cNext = cCurr;
qSoft = zeros(1, nIn);
delta = zeros(1, nIn);
updatedMask = false(1, nIn);
frozenReason = repmat("", 1, nIn);

if ~clgaOpts.enableUpdate
    frozenReason(:) = "update_disabled";
elseif validCount < clgaOpts.minValidSamples
    frozenReason(:) = "insufficient_valid_samples";
end
if ~clgaOpts.enableUpdate || validCount < clgaOpts.minValidSamples
    info = struct('applied', false, 'qSoft', qSoft, 'delta', delta, ...
        'updatedEdgeMask', updatedMask, 'updatedEdgeCount', 0, 'frozenReason', frozenReason);
    return
end

if isfield(clgaOpts, 'authorizationUpdateRule') && string(clgaOpts.authorizationUpdateRule) == "trust_heuristic"
    for m = 1:nIn
        if gateOpenCount(m) == 0
            frozenReason(m) = "gate_closed_full_window";
            continue
        end
        if ~isfinite(trustMeanVec(m))
            frozenReason(m) = "trust_history_unavailable";
            continue
        end
        rawStep = min(max(clgaOpts.chiCap * trustMeanVec(m), 0.0), clgaOpts.chiCap) - cCurr(m);
        [cNext(m), delta(m), updatedMask(m)] = apply_step(cCurr(m), rawStep, clgaOpts);
        if ~updatedMask(m)
            frozenReason(m) = "trust_target_reached";
        end
    end
    info = struct('applied', any(updatedMask), 'qSoft', qSoft, 'delta', delta, ...
        'updatedEdgeMask', updatedMask, 'updatedEdgeCount', sum(updatedMask), 'frozenReason', frozenReason);
    return
end

for m = 1:nIn
    if gateOpenCount(m) == 0
        frozenReason(m) = "gate_closed_full_window";
        continue
    end
    if ~edgeValid(m) || ~isfinite(qGrad(m))
        frozenReason(m) = "edge_gradient_invalid";
        continue
    end
    qm = qGrad(m);
    qSoft(m) = sign(qm) * max(abs(qm) - clgaOpts.tauQ, 0.0);
    rawStep = -clgaOpts.learningRate * qSoft(m);
    % Enforce one-sided direction compatibility when non-smooth branch switch occurred
    if isnan(winOneSidedSign(m))
        qSoft(m) = 0;
        frozenReason(m) = "conflicting_onesided_directions";
        continue
    elseif winOneSidedSign(m) > 0 && rawStep < 0
        qSoft(m) = 0;
        frozenReason(m) = "onesided_right_inconsistent_with_decrease";
        continue
    elseif winOneSidedSign(m) < 0 && rawStep > 0
        qSoft(m) = 0;
        frozenReason(m) = "onesided_left_inconsistent_with_increase";
        continue
    end
    [cNext(m), delta(m), updatedMask(m)] = apply_step(cCurr(m), rawStep, clgaOpts);
    if ~updatedMask(m)
        if qSoft(m) == 0
            frozenReason(m) = "within_deadzone";
        elseif cNext(m) == 0 || cNext(m) == clgaOpts.chiCap
            frozenReason(m) = "clamped_at_bound";
        else
            frozenReason(m) = "below_update_tolerance";
        end
    end
end

info = struct( ...
    'applied', any(updatedMask), ...
    'qSoft', qSoft, ...
    'delta', delta, ...
    'updatedEdgeMask', updatedMask, ...
    'updatedEdgeCount', sum(updatedMask), ...
    'frozenReason', frozenReason);
end

function [next, delta, updated] = apply_step(current, rawStep, opts)
requested = min(max(rawStep, -opts.deltaMax), opts.deltaMax);
next = min(max(current + requested, 0.0), opts.chiCap);
delta = next - current;
updated = abs(delta) > 1e-12;
end
