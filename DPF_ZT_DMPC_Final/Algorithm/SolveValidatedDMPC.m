function [u,fval,exitflag,output,final_record,attempt_records,active_nonlinear_fun,lambda] = ...
    SolveValidatedDMPC(objective,u0,lb,ub,nonlinear_fun,options, ...
    step,vehicle,projection_context)

% Solve an unchanged DMPC NLP with common validation and recorded retries.
attempt_records = repmat(BuildSolverDiagnostic(),1,4);
total_time = 0;
settings = DMPCSolverSettings();
active_nonlinear_fun = nonlinear_fun;
if nargin < 6 || isempty(options)
    options = settings.primary_options;
end
if nargin < 9 || isempty(projection_context)
    projection_context = struct('enabled',false);
end

% Attempt 1: caller-provided warm start and common active-set options.
[u,fval,exitflag,output,lambda,attempt_records(1),elapsed] = run_attempt( ...
    objective,u0,lb,ub,nonlinear_fun,options,step,vehicle,settings);
total_time = total_time + elapsed;
primary_exitflag = exitflag;
if attempt_records(1).solution_ok
    attempt_records = attempt_records(1);
    final_record = finish_record(attempt_records,primary_exitflag,total_time,false,false);
    final_record = attach_unprojected_context(final_record,projection_context);
    return
end

% Attempt 2: shifted/clipped warm start, unchanged objective and constraints.
if isfield(projection_context,'retry_options') && ~isempty(projection_context.retry_options)
    retry_options = projection_context.retry_options;
else
    retry_options = settings.retry_options;
end
shifted_start = [u0(2:end);u0(end)];
shifted_start = min(max(shifted_start(:),lb(:)),ub(:));
[u,fval,exitflag,output,lambda,attempt_records(2),elapsed] = run_attempt( ...
    objective,shifted_start,lb,ub,nonlinear_fun,retry_options,step,vehicle,settings);
total_time = total_time + elapsed;
if attempt_records(2).solution_ok
    attempt_records = attempt_records(1:2);
    final_record = finish_record(attempt_records,primary_exitflag,total_time,true,false);
    final_record = attach_unprojected_context(final_record,projection_context);
    return
end

% Optional Attempt 3 on the SAME fixed terminal target using a caller-supplied
% verified feasible witness (CLGA V2.5 mode: projection_context.enabled == false).
if (~isfield(projection_context,'enabled') || ~projection_context.enabled) && ...
        isfield(projection_context,'witness_start') && ~isempty(projection_context.witness_start)
    witness_start = min(max(projection_context.witness_start(:),lb(:)),ub(:));
    [u,fval,exitflag,output,lambda,attempt_records(3),elapsed] = run_attempt( ...
        objective,witness_start,lb,ub,nonlinear_fun,retry_options,step,vehicle,settings);
    total_time = total_time + elapsed;
    if ~attempt_records(3).solution_ok && isfield(projection_context, 'scaled_retry') && ...
            logical(projection_context.scaled_retry)
        retryTimer = tic;
        try
            [u,fval,exitflag,output,lambda,attempt_records(4),elapsed] = run_scaled_attempt( ...
                objective,witness_start,lb,ub,nonlinear_fun,retry_options,step,vehicle,settings,projection_context);
        catch err
            elapsed = toc(retryTimer);
            u = witness_start;
            fval = NaN;
            exitflag = -999;
            output = struct('message', string(err.message));
            lambda = struct('lower', [], 'upper', [], 'eqnonlin', [], 'ineqnonlin', []);
            attempt_records(4) = BuildSolverDiagnostic(step,vehicle,exitflag,output,u,lb,ub, ...
                nonlinear_fun,elapsed,fval,settings,lambda);
            attempt_records(4).scaled_retry_used = true;
        end
        total_time = total_time + elapsed;
        attempt_records = attempt_records(1:4);
    else
        attempt_records = attempt_records(1:3);
    end
    final_record = finish_record(attempt_records,primary_exitflag,total_time,true,false);
    final_record.feasible_sequence_available = true;
    final_record.feasible_sequence = witness_start;
    return
end

% One shared search either finds the raw target or supplies the closest
% configured feasible terminal target. It never changes dynamics or bounds.
if isfield(projection_context,'enabled') && projection_context.enabled
    [admission_u,admission_info] = search_terminal_admission_target( ...
        projection_context,u0,lb,ub,nonlinear_fun,step,vehicle,settings);
    total_time = total_time + admission_info.solve_time;
    if ~admission_info.valid
        attempt_records = attempt_records(1:2);
        final_record = finish_record( ...
            attempt_records,primary_exitflag,total_time,true,false);
        final_record.feasible_sequence_available = false;
        final_record.feasible_sequence = [];
        final_record.projection_trigger_reason = ...
            "configured_terminal_admission_search_found_no_valid_candidate";
        final_record = attach_admission_search(final_record,admission_info);
        final_record = attach_unprojected_context( ...
            final_record,projection_context,admission_info);
        return
    end
    reachable = admission_info.raw_residual <= settings.equality_tolerance;
else
    admission_u = min(max(u0(:),lb(:)),ub(:));
    admission_info = empty_admission_info();
    reachable = false;
end
if reachable
    [u,fval,exitflag,output,lambda,attempt_records(3),elapsed] = run_attempt( ...
        objective,admission_u,lb,ub,nonlinear_fun,retry_options,step,vehicle,settings);
    total_time = total_time + elapsed;
    attempt_records = attempt_records(1:3);
    final_record = finish_record(attempt_records,primary_exitflag,total_time,true,false);
    final_record.feasible_sequence_available = true;
    final_record.feasible_sequence = admission_u;
    final_record = attach_admission_search(final_record,admission_info);
    final_record = attach_feasibility(final_record,admission_info.raw_residual, ...
        admission_info.raw_components,admission_info.initial_count);
    final_record = attach_unprojected_context( ...
        final_record,projection_context,admission_info);
    return
elseif isfield(projection_context,'enabled') && projection_context.enabled
    active_nonlinear_fun = projection_context.constraint_factory( ...
        admission_info.applied_target);
    [u,fval,exitflag,output,lambda,attempt_records(3),elapsed] = run_attempt( ...
        objective,admission_u,lb,ub,active_nonlinear_fun,retry_options,step,vehicle,settings);
    total_time = total_time + elapsed;
    attempt_records = attempt_records(1:3);
    final_record = finish_record(attempt_records,primary_exitflag,total_time,true,true);
    final_record.feasible_sequence_available = true;
    final_record.feasible_sequence = admission_u;
    final_record = attach_admission_search(final_record,admission_info);
    final_record = attach_feasibility(final_record,admission_info.raw_residual, ...
        admission_info.raw_components,admission_info.initial_count);
    final_record = attach_projection_context( ...
        final_record,projection_context,admission_info,admission_info.raw_residual);
    return
else
    attempt_records = attempt_records(1:2);
end
final_record = finish_record(attempt_records,primary_exitflag,total_time,true,~reachable);
final_record.solver_failed_despite_reachable_target = reachable && ~final_record.solution_ok;
final_record.feasible_sequence_available = false;
final_record.feasible_sequence = [];
final_record = attach_unprojected_context(final_record,projection_context);
end

function [u,fval,exitflag,output,lambda,record,elapsed] = run_scaled_attempt( ...
    objective,start,lb,ub,nonlinear_fun,options,step,vehicle,settings,context)
controlScale = double(context.control_scale);
terminalScales = double(context.terminal_scales(:));
assert(isscalar(controlScale) && isfinite(controlScale) && controlScale > 0 && ...
    numel(terminalScales) == 3 && all(isfinite(terminalScales)) && all(terminalScales > 0), ...
    'CLGA:InvalidSolverScale', 'Control and terminal scales must be finite and positive.');
objectiveScale = max(1, abs(objective(start)));
scaledOptions = optimoptions(options, 'Algorithm', 'sqp', ...
    'SpecifyObjectiveGradient', true, 'SpecifyConstraintGradient', true, ...
    'OptimalityTolerance', min(options.OptimalityTolerance, 1e-9), ...
    'ConstraintTolerance', min(options.ConstraintTolerance, 1e-8), ...
    'StepTolerance', min(options.StepTolerance, 1e-12));
timer = tic;
[z,~,exitflag,output,scaledLambda] = fmincon( ...
    @(z) scaled_objective(z,objective,controlScale,objectiveScale), start/controlScale, ...
    [],[],[],[],lb/controlScale,ub/controlScale, ...
    @(z) scaled_constraints(z,nonlinear_fun,controlScale,terminalScales),scaledOptions);
% fmincon's scaled bounds can admit a tiny physical-unit overshoot.
% Clamp it and validate all original terminal constraints again below.
u = min(max(z * controlScale, lb(:)), ub(:));
fval = objective(u);
elapsed = toc(timer);
lambda = scaledLambda;
lambda.lower = scaledLambda.lower * objectiveScale / controlScale;
lambda.upper = scaledLambda.upper * objectiveScale / controlScale;
lambda.eqnonlin = scaledLambda.eqnonlin .* (objectiveScale ./ terminalScales);
lambda.ineqnonlin = scaledLambda.ineqnonlin * objectiveScale;
record = BuildSolverDiagnostic(step,vehicle,exitflag,output,u,lb,ub, ...
    nonlinear_fun,elapsed,fval,settings,lambda);
record.scaled_retry_used = true;
end

function [f,grad] = scaled_objective(z,objective,controlScale,objectiveScale)
if nargout > 1
    [f,grad] = objective(z * controlScale);
    grad = grad * (controlScale / objectiveScale);
else
    f = objective(z * controlScale);
end
f = f / objectiveScale;
end

function [c,ceq,gc,gceq] = scaled_constraints(z,nonlinear_fun,controlScale,terminalScales)
if nargout > 2
    [c,ceq,gc,gceq] = nonlinear_fun(z * controlScale);
    gc = gc * controlScale;
    gceq = controlScale * gceq * diag(1 ./ terminalScales);
else
    [c,ceq] = nonlinear_fun(z * controlScale);
end
ceq = ceq(:) ./ terminalScales;
end

function [u,fval,exitflag,output,lambda,record,elapsed] = run_attempt( ...
    objective,start,lb,ub,nonlinear_fun,options,step,vehicle,settings)
start = min(max(start(:),lb(:)),ub(:));
timer = tic;
[u,fval,exitflag,output,lambda] = fmincon(objective,start,[],[],[],[], ...
    lb,ub,nonlinear_fun,options);
elapsed = toc(timer);
record = BuildSolverDiagnostic(step,vehicle,exitflag,output,u,lb,ub, ...
    nonlinear_fun,elapsed,fval,settings,lambda);
end

function record = finish_record(attempts,primary_exitflag,total_time,retry_used,infeasible)
record = attempts(end);
record.primary_exitflag = primary_exitflag;
record.final_exitflag = record.exitflag;
record.attempt_count = numel(attempts);
record.retry_used = retry_used;
record.infeasible_target = infeasible;
record.solver_limit_reached = any([attempts.exitflag] == 0);
record.solve_time = total_time;
record.final_dmpc_solve_time = attempts(end).solve_time;
record.terminal_projection_used = false;
record.terminal_projection_norm = 0;
end

function value = component(x,index)
if numel(x) >= index
    value = x(index);
else
    value = NaN;
end
end

function record = attach_feasibility(record,best_ceq,best_components,initial_count)
record.feasibility_initial_count = initial_count;
record.feasibility_best_ceq = best_ceq;
record.feasibility_best_position = component(best_components,1);
record.feasibility_best_velocity = component(best_components,2);
record.feasibility_best_torque = component(best_components,3);
end

function record = attach_unprojected_context(record,context,search_info)
if ~isfield(context,'enabled') || ~context.enabled
    return
end
if nargin < 3
    search_info = empty_admission_info();
end
raw = reshape(context.raw_target,1,[]);
record.raw_terminal_target = raw;
record.applied_terminal_target = raw;
neighbor = value_or(context,'neighbor_reference',raw);
record.neighbor_terminal_reference = reshape(neighbor,1,[]);
scales = required_scales(context);
record.terminal_projection_scales = scales;
record.raw_neighbor_terminal_error = norm((raw-neighbor)./scales);
record.applied_neighbor_terminal_error = record.raw_neighbor_terminal_error;
record.applied_target_terminal_residual = record.original_ceq_violation;
if search_info.valid
    record.free_terminal_target = reshape(search_info.free_target,1,[]);
    record.free_terminal_normalized_norm = search_info.free_normalized_norm;
end
record = attach_context_metadata(record,context);
end

function record = attach_projection_context(record,context,info,raw_residual)
record.terminal_projection_used = true;
record.terminal_projection_norm = norm(info.delta);
record.raw_terminal_target = reshape(context.raw_target,1,[]);
record.applied_terminal_target = reshape(info.applied_target,1,[]);
record.free_terminal_target = reshape(info.free_target,1,[]);
neighbor = value_or(context,'neighbor_reference',context.raw_target);
record.neighbor_terminal_reference = reshape(neighbor,1,[]);
record.terminal_projection_position = info.delta(1);
record.terminal_projection_velocity = info.delta(2);
record.terminal_projection_torque = info.delta(3);
record.terminal_projection_normalized_norm = info.normalized_norm;
record.terminal_projection_scales = reshape(info.scales,1,3);
record.free_terminal_normalized_norm = info.free_normalized_norm;
record.projection_improves_over_free = ...
    info.normalized_norm <= info.free_normalized_norm + 1e-12;
record.raw_neighbor_terminal_error = norm( ...
    (context.raw_target(:)-neighbor(:))./info.scales);
record.applied_neighbor_terminal_error = norm( ...
    (info.applied_target(:)-neighbor(:))./info.scales);
record.terminal_projection_solve_time = info.solve_time;
record.raw_target_reachability_residual = raw_residual;
record.applied_target_terminal_residual = info.applied_residual;
record.projection_trigger_reason = ...
    "raw_terminal_target_not_found_feasible_by_configured_search";
record = attach_context_metadata(record,context);
end

function record = attach_admission_search(record,info)
record.terminal_admission_search_time = info.solve_time;
record.projection_search_time = info.solve_time;
record.terminal_admission_start_count = info.initial_count;
record.terminal_admission_expanded_search = info.expanded_search_used;
end

function record = attach_context_metadata(record,context)
record.projection_receiver = value_or(context,'receiver',NaN);
sender = value_or(context,'sender',[]);
if isempty(sender)
    record.projection_sender = "";
else
    record.projection_sender = strjoin(string(sender),",");
end
record.projection_time = value_or(context,'time',NaN);
record.lambda_at_projection = value_or(context,'lambda',NaN);
record.R_data_at_projection = value_or(context,'R_data',NaN);
record.R_phy_at_projection = value_or(context,'R_phy',NaN);
record.R_dp_at_projection = value_or(context,'R_dp',NaN);
record.projection_lambda_by_sender = format_sender_values( ...
    sender,value_or(context,'lambda_by_sender',record.lambda_at_projection));
record.projection_R_data_by_sender = format_sender_values( ...
    sender,value_or(context,'R_data_by_sender',record.R_data_at_projection));
record.projection_R_phy_by_sender = format_sender_values( ...
    sender,value_or(context,'R_phy_by_sender',record.R_phy_at_projection));
record.projection_R_dp_by_sender = format_sender_values( ...
    sender,value_or(context,'R_dp_by_sender',record.R_dp_at_projection));
end

function [best_u,info] = search_terminal_admission_target( ...
    context,u0,lb,ub,original_fun,step,vehicle,settings)
timer = tic;
assert(isfield(context,'raw_target') && numel(context.raw_target)==3);
assert(isfield(context,'rollout_terminal') && ...
    isa(context.rollout_terminal,'function_handle'));
assert(isfield(context,'constraint_factory') && ...
    isa(context.constraint_factory,'function_handle'));
raw = context.raw_target(:);
scales = required_scales(context).';
previous = value_or(context,'previous_valid_sequence',u0);
starts = [ ...
    min(max(u0(:),lb(:)),ub(:)), ...
    min(max([u0(2:end);u0(end)],lb(:)),ub(:)), ...
    min(max(previous(:),lb(:)),ub(:)), ...
    (lb(:)+ub(:))/2];
starts = unique(starts.','rows','stable').';
best_value = Inf;
best_u = starts(:,1);
best_target = context.rollout_terminal(best_u);
free_target = context.rollout_terminal(min(max(u0(:),lb(:)),ub(:)));
free_value = sum(((free_target(:)-raw)./scales).^2);
[best_u,best_target,best_value,valid_count] = evaluate_admission_starts( ...
    starts,best_u,best_target,best_value,context,raw,scales, ...
    lb,ub,original_fun,settings);
expanded_search_used = false;
initial_count = size(starts,2);
if valid_count == 0
    expanded_search_used = true;
    expanded = expanded_starts(u0,lb,ub,step,vehicle,settings);
    initial_count = initial_count + size(expanded,2);
    [best_u,best_target,best_value,valid_count] = evaluate_admission_starts( ...
        expanded,best_u,best_target,best_value,context,raw,scales, ...
        lb,ub,original_fun,settings);
end
active_fun = context.constraint_factory(best_target);
[c,ceq] = active_fun(best_u);
bound_violation = max([max(lb(:)-best_u(:)),max(best_u(:)-ub(:)),0]);
inequality_violation = max([c(:);0]);
applied_residual = max(abs(ceq(:)));
delta = best_target(:)-raw;
info = struct( ...
    'valid',valid_count>0 && isfinite(best_value) && ...
    bound_violation<=settings.bound_tolerance && ...
    inequality_violation<=settings.inequality_tolerance && ...
    applied_residual<=settings.equality_tolerance, ...
    'applied_target',reshape(best_target,1,[]), ...
    'free_target',reshape(free_target,1,[]), ...
    'delta',delta,'normalized_norm',sqrt(best_value), ...
    'scales',scales, ...
    'free_normalized_norm',sqrt(free_value), ...
    'solve_time',toc(timer),'applied_residual',applied_residual, ...
    'raw_residual',max(abs(delta)), ...
    'raw_components',abs(delta), ...
    'initial_count',initial_count, ...
    'expanded_search_used',expanded_search_used, ...
    'bound_violation',bound_violation, ...
    'inequality_violation',inequality_violation);
end

function [best_u,best_target,best_value,valid_count] = ...
    evaluate_admission_starts(starts,best_u,best_target,best_value, ...
    context,raw,scales,lb,ub,original_fun,settings)
valid_count = 0;
for kk = 1:size(starts,2)
    try
        candidate = fmincon(@(z) terminal_distance( ...
            z,context.rollout_terminal,raw,scales),starts(:,kk), ...
            [],[],[],[],lb,ub,@(z) projection_constraints(original_fun,z), ...
            settings.projection_options);
    catch
        continue
    end
    candidate = min(max(candidate(:),lb(:)),ub(:));
    [c,~] = original_fun(candidate);
    terminal = context.rollout_terminal(candidate);
    value = sum(((terminal(:)-raw)./scales).^2);
    c_violation = max([c(:);0]);
    if all(isfinite([candidate;terminal(:);value])) && ...
            c_violation<=settings.inequality_tolerance
        valid_count = valid_count + 1;
        if value < best_value
            best_value = value;
            best_u = candidate;
            best_target = terminal;
        end
    end
end
end

function starts = expanded_starts(u0,lb,ub,step,vehicle,settings)
n = numel(u0);
starts = [ ...
    lb(:)+0.25*(ub(:)-lb(:)), ...
    lb(:)+0.75*(ub(:)-lb(:)), ...
    lb(:),ub(:), ...
    min(max(mean(u0(:))*ones(n,1),lb(:)),ub(:))];
stream = RandStream('mt19937ar','Seed',200000+1000*step+vehicle);
starts = [starts,lb(:)+(ub(:)-lb(:)).*rand(stream,n, ...
    settings.projection_random_starts)];
end

function value = terminal_distance(u,rollout,raw,scales)
terminal = rollout(u);
residual = (terminal(:)-raw)./scales;
value = sum(residual.^2);
end

function [c,ceq] = projection_constraints(original_fun,u)
[c,~] = original_fun(u);
ceq = [];
end

function value = value_or(s,name,default)
if isfield(s,name)
    value = s.(name);
else
    value = default;
end
end

function scales = required_scales(context)
assert(isfield(context,'scales') && numel(context.scales)==3, ...
    'projection_context.scales must contain [position velocity torque].');
scales = reshape(context.scales,1,3);
assert(all(isfinite(scales) & scales>0), ...
    'Terminal-admission scales must be finite and positive.');
end

function text = format_sender_values(senders,values)
senders = reshape(senders,1,[]);
values = reshape(values,1,[]);
if isempty(senders)
    text = "";
    return
end
if isscalar(values) && numel(senders)>1
    values = repmat(values,size(senders));
end
assert(numel(values)==numel(senders), ...
    'Sender and per-sender diagnostic lengths differ.');
parts = strings(1,numel(senders));
for kk = 1:numel(senders)
    parts(kk) = sprintf('%g:%.6g',senders(kk),values(kk));
end
text = strjoin(parts,';');
end

function info = empty_admission_info()
info = struct('valid',false,'solve_time',0,'free_target',[NaN NaN NaN], ...
    'free_normalized_norm',NaN,'raw_residual',NaN, ...
    'raw_components',[NaN;NaN;NaN],'initial_count',0, ...
    'expanded_search_used',false);
end
