function out = CLGA5FigWindowStats(w, tauQ)
% Classify archived window edges using the realized authorization change.
out.delta = w.cAfter - w.cBefore;
out.updated = abs(out.delta) > 1e-12;
out.deadzone = w.edgeGradValid & abs(w.q_KKT) <= tauQ & ~out.updated;
out.frozen = ~w.edgeGradValid | strlength(string(w.frozenReason)) > 0;
end
