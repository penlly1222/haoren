function [u_execute,record] = SelectExecutedControl( ...
    u_candidate,u0,lb,ub,record,nonlinear_fun,objective)

% Select a validated optimizer solution, a validated feasible sequence, or
% a bounded emergency control while preserving the optimizer failure flag.
if record.solution_ok
    u_execute = u_candidate(:);
    record.executed_control_valid = true;
    record.executed_constraint_valid = true;
    record.executed_bound_violation = record.bound_violation;
    record.executed_inequality_violation = record.nonlinear_inequality_violation;
    record.executed_ceq_violation = record.original_ceq_violation;
    if record.terminal_projection_used
        record.applied_target_terminal_residual = record.original_ceq_violation;
    end
    return
end
settings = DMPCSolverSettings();
if record.feasible_sequence_available
    feasible = record.feasible_sequence(:);
    validation = validate_executed(feasible,lb,ub,nonlinear_fun,objective,settings);
else
    validation = struct('valid',false);
end
if isfield(validation,'valid') && validation.valid
    u_execute = feasible;
    record.fallback_used = true;
    if record.terminal_projection_used
        record.fallback_type = "validated_projection_sequence";
        record.fallback_reason = "projected_optimizer_failed_validated_projection_executed";
        record.validated_projection_sequence_used = true;
    else
        record.fallback_type = "validated_feasible_sequence";
        record.fallback_reason = "optimizer_failed_feasible_sequence_executed";
    end
    record.emergency_fallback = false;
else
    u_execute = min(max(u0(:),lb(:)),ub(:));
    validation = validate_executed(u_execute,lb,ub,nonlinear_fun,objective,settings);
    record.fallback_used = true;
    record.fallback_type = "emergency_bounded_warm_start";
    record.emergency_fallback = true;
    if record.infeasible_target
        record.fallback_reason = "infeasible_target";
    elseif record.solver_limit_reached
        record.fallback_reason = "solver_limit_reached";
    else
        record.fallback_reason = "solver_failed_despite_reachable_target";
    end
end
record.executed_control_valid = validation.finite_ok && ...
    validation.bound_violation <= settings.bound_tolerance;
record.executed_constraint_valid = validation.inequality_violation <= ...
    settings.inequality_tolerance && validation.ceq_violation <= ...
    settings.equality_tolerance;
record.executed_bound_violation = validation.bound_violation;
record.executed_inequality_violation = validation.inequality_violation;
record.executed_ceq_violation = validation.ceq_violation;
if record.terminal_projection_used
    record.applied_target_terminal_residual = validation.ceq_violation;
end
end

function validation = validate_executed(u,lb,ub,nonlinear_fun,objective,settings)
validation.finite_ok = ~isempty(u) && all(isfinite(u));
validation.bound_violation = Inf;
validation.inequality_violation = Inf;
validation.ceq_violation = Inf;
validation.objective_finite = false;
validation.valid = false;
if ~validation.finite_ok
    return
end
validation.bound_violation = max([max(lb(:)-u(:)),max(u(:)-ub(:)),0]);
try
    [c,ceq] = nonlinear_fun(u);
    validation.inequality_violation = max([c(:);0]);
    validation.ceq_violation = max(abs(ceq(:)));
    validation.objective_finite = isfinite(objective(u));
catch
    return
end
validation.valid = validation.bound_violation <= settings.bound_tolerance && ...
    validation.inequality_violation <= settings.inequality_tolerance && ...
    validation.ceq_violation <= settings.equality_tolerance && ...
    validation.objective_finite;
end
