function [Kscaled, scale] = EquilibrateCLGAKKT(K)
% Symmetric diagonal equilibration preserves the original KKT system.
% Residuals are still checked against K in physical units after the solve.
scale = ones(size(K, 1), 1);
Kscaled = K;
for k = 1:12
    rowNorm = max(abs(Kscaled), [], 2);
    if any(~isfinite(rowNorm) | rowNorm <= 0)
        break
    end
    adjustment = 1 ./ sqrt(rowNorm);
    Kscaled = adjustment .* Kscaled .* adjustment';
    scale = scale .* adjustment;
end
end
