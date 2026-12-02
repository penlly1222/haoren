# CLGA V2.5 在既有车辆编队 DMPC 项目中的实施方案

这份交接件面向负责修改仿真工程的 AI agent。目标是在原有 TPF/TPLF 仿真的正常入口中，接入按边连续授权、可达终端修正和基于实际执行轨迹的闭环梯度。开发顺序是先复现原工程，再验证固定授权下的控制器，最后接通授权更新。**决定是否开启学习的验收项，是逐边解析方向与同一窗口完整闭环重放差分的一致性。**

## 1. 原项目入口和逐文件改造对照

工程位于 `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final`，本方案以其中 44 个 MATLAB 源文件所在的版本为准。现有框架已经完成车辆动力学、按边 DPF、两套拓扑、输入序列优化和假设轨迹移位。最适合的接入点是两条 Proposed 仿真路径。正式配置是 V0 外部领航、V1–V15 为受控车，`Ts=0.1 s`、`Np=20`、`d=20 m`、时长 18 s。项目 README 列出的验证环境为 MATLAB R2025a 和 Optimization Toolbox 25.1。本次在当前机器完成源码与公式对照，未找到可用的 MATLAB 运行环境，以下命令和数值回归留给实施时执行。[原工程说明](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/README.md:28>) · [V2.5 方法原文](<C:/Users/penlly/Desktop/DMPC2/CLGA_V25_Method_Final.md>)

### 真实入口和基线命令

先在 MATLAB 中进入工程根目录。下面的命令沿已有两条 Proposed 入口运行无异常场景，使用正式时长，结果写入同一新建临时目录。该实验为后续核对前几拍控制和整段结果保存参考数据。

```matlab
cd('C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final')
projectRoot = SetupPaths();
parameterFile = fullfile(projectRoot,'Parameters','PlatoonParameter_15veh_T18.mat');
baselineDir = tempname;
mkdir(baselineDir)
nominal = struct('attack_type',"none");
opts = struct('enable_terminal_specific_admission',true, ...
              'terminal_admission_mode',"direct_evidence");
tpfOpts = opts;
tpfOpts.tpf_reference_mode = "zheng";
[summaryTPF,fileTPF] = SimulateTPF(nominal,baselineDir, ...
    'TPF_Proposed_NoAttack',false,"proposed",true,parameterFile,[],tpfOpts);
[summaryTPLF,fileTPLF] = SimulateTPLFProposed(nominal,baselineDir, ...
    'TPLF_Proposed_NoAttack',false,true,parameterFile,[],opts);
```

原正式主对照命令是 `SetupPaths; report = RunTPFTPLF15VehMainComparison(true);`。它在项目规定目录生成两种拓扑各自的 Original 和 Proposed 结果，包括 4 份无异常和 4 份冻结场景 MAT。有现存正式结果时用独立工程副本复现。`RunAll` 还会运行额外对照并绘制论文图。V2.5 迭代可从上面的两个独立入口启动。当前源码包包含 3 个输入 MAT，README 记载的旧版测试结果和外部验证脚本不在包中。[主对照与参数检查](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/RunTPFTPLF15VehMainComparison.m:19>) · [两种 Proposed 的正式调用参数](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/RunTPFTPLF15VehMainComparison.m:75>) · [全部实验调度](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/RunAll.m:29>)

### 对照源码实施

| 负责的改动 | 当前代码行为 | 给 agent 的动作和定位 |
|---|---|---|
| A · 输入来源、门控与对齐 | 两个 runner 都对所有普通发送方读取 `Postion(step-1,sender)` 和 `Velocity` 来构建 `Xsafe`，并用这些值校正旧报文。丢包会移位沿用旧包，首次丢包且无历史会报错 | 在通信模拟和控制器之间构造接收记录，提供真实到包、新鲜度和完整性。仿真真值只在传感器生成或离线评价中读取。远端边使用报文时标/重叠区和包内可用证据。首次缺包走明确的无通信路径。[TPF 接收与保持](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPF.m:372>) · [TPF 读取真值](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPF.m:414>) · [TPLF 对应位置](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPLFProposed.m:300>) · [旧包对齐](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/AlignPreviousPacket.m:10>) |
| A · DPF 与 Running | `TrajectoryRisk` 把缺失的独立位置/速度与坏包共用一条失败分支。`TrustAdmission` 已输出两种 λ，并在每条边上直接混合 `Xsafe_target`。两套 Running 都对每个邻居计算 `(1−lambda)` Fallback | 保留历史信任、双 λ 和发送车型物理包络。拆开报文有效、独立观测有效、时序证据可用。为无观测模式明确可用证据的融合与标定，保存证据掩码。V2.5 从分开的通信与独立参考重新组装，使用共享 Running 核。旧接口仍供旧模式调用。[风险入口](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/TrajectoryRisk.m:7>) · [双通道与旧混合](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/TrustAdmission.m:36>) · [TPF 代价](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/TPFDPFZTRunningCost.m:49>) · [TPLF 代价](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/TPLFDPFZTRunningCost.m:40>) |
| A · 拓扑与终端候选 | Zheng TPF 的 V1 无普通边，V2 一条普通边且原终端含 V0，V3 起两条，Q 从 V3 起为零。TPLF 各车取领航参考，V2 起旧终端分母为邻居数加一。TPF 还有局部边平均、恒速参考及终端覆盖分支 | V0 的独立来源和每车可用性进入配置。基准中若模拟可信 V0 下发，应显式声明 Zheng TPF 的 V1/V2 和 TPLF 对应接收方。不可用时按可用来源构造 `Xdes` 与式（13）。V3+ 的 Zheng TPF 在 `Q=0` 时允许跳过全局期望项。V2.5 不走旧的二次平均、恒速终端覆写和已撤权通信转入 `Xdes` 的路径。[TPF 权重](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPF.m:145>) · [TPF 参考与邻居](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPF.m:320>) · [可选参考](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPF.m:481>) · [V2 终端](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPF.m:541>) · [TPLF 领航入口](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPLFProposed.m:242>) · [TPLF 原分母](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPLFProposed.m:387>) |
| B · 可达修正 | `SolveValidatedDMPC` 先尝试主优化及重试，失败后按三维 `[p,v,T]` 距离搜索。`projection_constraints` 设置 `ceq=[]`，再用所获三元组回代。`TerminalCoordinationConstraints` 检查 `T_N−T0` | 在 V2.5 主优化前调用独立终端修正。输出投影使用二维 `[p,v]` 和正定 `W_T`，搜索始终约束 `T_N−h(v_N)=0`。主优化收到固定目标后只允许在该目标上重试。复用动力学、确定性初值和分项诊断。新增一个回归样本，证明旧三维目标即使回代通过，也不能替代对平衡残差的独立检查。[旧求解流程](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/SolveValidatedDMPC.m:18>) · [旧搜索目标](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/SolveValidatedDMPC.m:297>) · [旧搜索等式](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/SolveValidatedDMPC.m:339>) · [原三项等式](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/TerminalCoordinationConstraints.m:25>) |
| C · 执行与移位 | `SelectExecutedControl` 会选主解、可行备份序列，或对热启动序列做输入盒裁剪。随后两个 runner 都把返回序列的首项直接写入 `U`。`UpdateAssumedTrajectory` 已从下一实际状态重新 rollout，但尾部从重算后的 `Temp(Np,2)` 求平衡转矩 | 分存 `Ustar/uCmd/uApplied`，在执行点插入式（24）的独立监督器。V2.5 正常移位显式传入名义终速 `vStar_T`。首步被覆盖时，可重算的尾端速度与名义终速会不同。主解缺失时只移位合格备份计划，或将广播标为不可用并冻结相关学习。[序列回退](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/SelectExecutedControl.m:19>) · [移位尾部](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/UpdateAssumedTrajectory.m:10>) · [TPF 执行](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPF.m:713>) · [TPLF 执行](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPLFProposed.m:472>) |
| D/E · 闭环记录与方向 | 求解器仅接四个 `fmincon` 输出。当前 MAT 有风险、准入、投影和部分时延日志，广播的默认历史不足以重放每条边每一拍。现有 `velocity_error` 相对 V0，`spacing_error` 来自队列真值 | 为最终有效解保存对应乘子和活跃约束，新增窗口快照与全时域接收记录。将用于学习的独立前车误差单列，原字段供旧车队图表。仿真指标、主优化代价 `Cost` 和新闭环任务损失各有独立字段。[fmincon 输出](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/SolveValidatedDMPC.m:112>) · [旧队列指标](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPF.m:726>) · [TPF 结果字段](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPF.m:772>) · [TPLF 结果字段](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPLFProposed.m:539>) |

### 建议的修改边界

两条 Proposed 入口末尾各追加可选的 `clgaOptions`（TPF 第 10 个参数，TPLF 第 9 个），默认空时仍走旧逻辑。建议增设 `Simulation/RunCLGAV25Comparison.m` 来装配参数、调用这两个入口并写 `results_clga_v25/<run_id>/`。TPF 现有 `mode` 仅接受 `original/proposed`，在 `proposed` 且显式给定配置时选择 V2.5 即可。在新结果中写清 `method` 和 `source_chain`。原正式调度、Original、Zhang、历史结果路径及同时提供 `Position/Postion` 的字段契约继续用于基线。

建议用少量 MATLAB 函数承载共享逻辑。`Algorithm/BuildCLGAReferences.m` 对应 A，`ProjectCLGATerminal.m` 对应 B，`FilterCLGAInput.m` 对应 C，`ReplayCLGAWindow.m` 对应 D，`DifferentiateCLGAStep.m` 对应 E。窗口的开启、累积和提交由 runner 调度并在两种拓扑间共享。以上为拟新增文件名。车辆推进直接调用 `VehicleDynamics`，后续方向函数与它共用车型参数。旧版运行时依赖与新参数分开存储。[车辆模型](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/VehicleDynamics.m:4>) · [搜索路径](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/SetupPaths.m:1>)

用原工程结果做回归时，比较状态、输入、代价、两种 λ、已用终端和回退状态，并分别记录耗时。固定授权新控制器与旧 Proposed 在可观测性、终端修正和安全监督上有设计差异，差值应按模块解释。验证原模型相容性的强测试是关闭 V2.5 选项后，在同一求解环境下重现原运行结果。


## 2. 第一阶段交付哪些接口

沿用 MATLAB 现有矩阵布局。`N=Np=20`。`X0` 是 `1×3`，`Vehicle_Type=[Mass,R,g,f,Eta,Ca,Tao]`。优化变量 `u` 是 `Np×1`，`Pa/Va` 为 `(Np+1)×Num_veh`，`ua` 为 `Np×Num_veh`。每个 `Xa/Xdes/Xcomm` 是 `(Np+1)×2`。边键始终按 `(receiver,sender)`，梯度可按普通入边列堆叠为 `DUstar: Np×nIn`、`Sx: 3×nIn`，V1 可有零列。MAT 的 `Position/Postion` 是位置，`Torque` 是实际转矩状态，`U` 才存执行命令。[TPF 缓冲区预分配](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPF.m:249>) · [车辆参数顺序](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPF.m:315>)

| 建议职责 | 输入 | 必须返回或持有的数据 |
|---|---|---|
| 边输入和观测适配 | 接收方、发送方、时刻、对齐报文、DPF、传感器配置、可信外部源 | 稳定边键 `(i,j)`，观测与报文各自的可用标志，证据掩码、时间戳、`lambdaRun, lambdaTer, gate`、可用参考及来源 |
| 构建 Running 与终端候选 | 边输入、锁存的 `c`、自车有效参考、各车型权重 | 各代价项、两通道有效权重、终端分子分母与候选、锚点状态、分支固定时的显式方向 |
| 终端修正 | 当前实际状态、候选、共享动力学和输入盒、确定性初值 | 修正输出、可回代的见证输入、分项残差、求解状态、投影分支及求方向所需信息 |
| 主 DMPC、执行和广播 | 实际初态、Running、修正终端、假设轨迹、独立安全输入 | 最优全时域控制与状态、乘子或重建信息、首步命令、实际执行输入、执行模式、下一拍假设轨迹 |
| 窗口、方向和重放 | 窗口初始快照、外部输入带、每拍求解记录、有效样本与边键 | 条件模型损失、逐边方向及有效标志、失效原因、更新前后剂量、可重复的诊断记录 |

窗口内按边保存一个 `c`，控制器逐拍读取即时 `gate`。初始剂量、`chiCap`、`H`、最少有效样本数、步长、死区和每窗变化限幅均进入同一配置。车辆参数、正定或半正定权重、单位标度、传感器质量、延迟及各类数值容差注明来源。原文未给定的一组数值，应标为实验设置并随运行结果保存。

现有 `TrustParameters` 的代码默认值包括 `lambda_min=.05, Qs=80, Qs_v=0`，运行时会加载 `RiskFusion_v2_Calibration.mat` 覆盖同名字段，应记录加载后的值。可将 `diag([Qs,Qs_v])` 作为零改动权重对照，`rhoSens` 独立配置。`TrustParameters.alpha/rho` 已有其他含义。TPF 的局部变量 `H` 已用作历史数组模板，建议新参数使用 `clgaOptions.windowLength/learningRate/rhoSens`。[信任参数和校准加载](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Parameters/TrustParameters.m:14>) · [TPF 历史模板](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPF.m:182>)

## 3. 按依赖实施的六个工作包

### A　先打通观测、DPF 和双通道代价

**所需输入**为原基线、拓扑和传感器映射。用实际独立观测可用性划分普通边。典型 TPF 对前车建立雷达参考，对前二车仅接收报文。遮挡时更新分类。TPLF 的领航数据只有在配置了实际可用的独立源时才能进入可信参考集。检查原有 `y_des` 的构造同样满足在线可用性，缺源时采用有出处的本地策略并记模式。同一领航信息若被两个接口暴露，核对身份及设计权重以防重复计入。

- 按式（4）接入 DPF 的历史信任、终端风险和门控，检查 `0 ≤ lambdaTer ≤ lambdaRun ≤ 1`。无独立观测的边只使用可用证据，记录缺失维度及其处理规则。原 DPF 对该输入没有定义时，先以保守门控处理并标明策略。受控的录制序列可用于开发控制模块，单独验收真实 DPF 适配。

  无独立观测边的可执行起点是把 `TrajectoryRisk` 拆成首点观测、跨报文重叠检验、包内物理一致性三组。前二车缺独立雷达时，首点通道标缺失，用时标平移对齐前后报文的重叠部分，保留按发送车型计算的物理检验。将此配置单列标定。例如可试验用有效跨包风险与物理风险融合更新历史信任，终端采用有效物理风险并受历史信任上限约束。该融合规则是待验证的工程选择。记录首包无重叠、报文失效、证据足够三个状态及对应门控，分别测有效覆盖率和误判率。验收至少包含一条在 `gate=1` 时实际参与控制的不可观测边。[跨报文及数据风险](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/TrajectoryRisk.m:31>) · [物理风险](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/TrajectoryRisk.m:103>) · [发送车型包络](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/BindVehicleTrustParameters.m:3>)
- 按式（5）做报文时序对齐和车距平移 `dij=(i−j)d0`。确认原报文是否已平移。只有实际可观测边才构造基于本拍独立位置、速度的匀速 Fallback。报文缺失先分支处理，避免以零权重乘缺失值产生 NaN。
- 按式（6）计算 `wRun=lambdaRun·gate·c` 和 `wTer=lambdaTer·gate·c`。式（7）保留自车期望、平衡转矩、自身假设轨迹三项。式（8）中可观测边用 `wRun·通信二次项 + (1−wRun)·rhoSens·Fallback二次项`，式（9）中不可观测边只有通信项。实际优化的 Running 覆盖 `s=0,…,N−1`。为后续式（11）单测特意选取 `G ≠ rhoSens·Qfb`。
- 按式（13）构造终端。每条可观测边贡献 `yFb+wTer·(yComm−yFb)` 和一个分母单位。每条不可观测边贡献 `wTer·yComm` 和 `wTer`。每个可用可信外源贡献相应终端参考和一个分母单位。先数独立锚点，锚点为零时跳过式（13），即使仅通信边仍有正权重。取有验证依据、适用于当前状态和感知条件的备用终端目标并复核见证。若未配置这样的目标，记录“无独立锚点、无合格备用目标”，进入安全处理。按式（14）分别实现固定参考下的两个商导数。

**通过条件**见第 5 节用例 1–3。先以固定剂量运行，保留同一时刻通信、Fallback、终端等每项贡献。门控关闭要立即生效。门控开启且剂量在零时仍要保留可用通信参考供可行增权方向计算。

### B　把终端融合和可达修正分成两步

**所需输入**为 A 的终端候选，以及与正式优化一致的动力学和输入盒。实现可共用的 `rollout(x,U) → (X,Y_T,e_T)`，其中 `e_T=T_N−h(v_N)`。所有见证均用该函数独立回代复核，分别保存位置、速度、转矩、输入边界及适用的动力学残差，按单位设容差。

1. **验证当前候选。** 按式（17a、17b）寻找同时满足 `Y_T=yBar`、`e_T=0` 和输入盒的序列。验证通过时，终端输出直接取原候选。搜索失败只记录“未找到候选见证”，继续做第一层投影。
2. **求输出投影。** 按式（16、17）在满足平衡终端与输入盒的序列上，仅最小化 `0.5·||Y_T−yBar||²_WT`。对多解采用可重放的初值、候选排序和选解规则。保存最优已验目标值、终端输出及求解状态。局部非凸求解器产出可验证见证时，可报告可行性。全局最优性需另有全局界或解析基准。未得到合格结果则进入预定义的降级路径，保存失败原因。
3. **固定输出选见证。** 按式（18），固定上一步的输出和平衡约束，再选择最接近 `h(vBar_T)·1` 的可行输入序列，供热启动或回代验证。第一层保持原输出目标。欠秩的输入冗余可用秩揭示分解处理。两层的状态和残差分别记录。
4. **为导数标记分支。** 当前点可达和邻域稳健可达分开记录。式（21）成立时用 `DyStar=DyBar`。一个可核查的充分条件是存在严格输入内点见证，且 `∂(p_T,v_T,e_T)/∂U` 满行秩 3，光滑模型下可由隐函数定理建立局部结论。数值秩或盒裕度不可靠时，按式（20a）对真实修正函数同时扰动 `(yBar,x)`。保存多个步长、扰动方向和实际分支，边界用相容单侧。

**通过条件**见用例 4–5。主求解器收到的必须是经验证的目标，见证的二级目标只在终端模块内部使用。

### C　接入正式优化、安全执行和广播记忆

**所需输入**为 A、B 和原主循环。式（23）以实际状态为初值，沿相同离散模型预测，设置输入盒和三个终端标量等式 `p_N=pStar, v_N=vStar, T_N=h(v_N)`。本工程已经采用仅优化输入的单重射击。保留 `Np×1` 决策量，统一计算 `X(U,x0)`，在凝聚问题上求方向。主问题若重试可沿用已有 active-set/SQP 选项，目标和终端保持同一版本，记录最终选中的求解尝试与热启动。[主解与重试配置](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/DMPCSolverSettings.m:8>)

每拍区分 `uCmd=Ustar(1)` 和 `uApplied`。按式（24）用独立前车感知、最坏制动及扰动包络检查“候选首步输入 + 后续备份策略”的整个短时域。给定式（3），本拍命令首先影响下一拍转矩、第二拍速度、第三拍位置。检查时域和备份必须体现此滞后。式（25）的区间裁剪需要区间结构的依据。其他情形采用与模型适配的可验证一维搜索或安全 QP。记录集合空、感知缺失、时限超出、主优化失败及各自的处理。对于空集，执行已有验证覆盖的紧急策略，并记“本拍安全认证失败”。缺少可靠备份或所需感知时，将相应实验标为未获认证，无法可信推进时终止该条轨迹并记录原因。

安全模块的实现输入为独立前车测量及其误差界、`d_min`、本车车型与输入盒、前车制动包络、备份策略和 `Ns`。可先在一维候选输入区间上用保守区间 rollout 对每个子区间逐步计算车距下界，保留所有时刻下界非负的子区间，再从已认证子区间中取距离命令最近的输入。无法判定的子区间继续细分或标记未知。有已验证的单调性和区间结构时可进一步简化。分别记录“已证非空”“已证为空”“计算预算内未能证明”，后两种状态进入事先验证的备份处理。没有足够信息证明安全的场景单列评价。现有 `SafeTrajectory` 只是前车匀速参考，`safe_accel_min/max` 本身也不足以构造该证书。[原匀速参考](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/SafeTrajectory.m:1>)

车辆和控制器记忆从实际执行结果推进。先算实际下一状态，再将 `Ustar(2:end)` 移位、尾部追加 `h(vStar_T)`，从实际下一状态重新 rollout，产生下一版假设轨迹并广播。所有车辆在同一拍消费约定时标的报文，保存新旧缓冲区，避免车号循环顺序改变输入。下一拍从实际状态重检终端可达性。式（26）的移位见证有首步未覆盖、名义模型精确、追加输入合法等条件。

若终端修正或主求解失败，日志分别给出 `planValid`、`moveSource`、`safetyStatus`、`broadcastValid` 与 `gradientValid`。有合格备份计划时可从实际下一状态重算广播，同时记录使用的备份尾项。只有单个备份输入而无可信计划时，当前步可按备份适用条件执行，下一广播标为不可用。补做一次完整的“失败、邻车收不到广播、恢复、重新起窗”回归。

**通过条件**为固定授权的端到端测试。主动选一个安全监督改变命令的仿真样本，逐项验证状态、下一拍假设轨迹、广播、损失采用的都是真正执行的输入或由其产生的状态。

### D　先建立损失、窗口和有限差分基准

**所需输入**为 C 已能运行的同一条闭环。按式（27、28）实现 `loss(k)`。位置与速度误差取 `k+1` 的独立参考与实际状态，输入变化取 `uApplied(k)−uApplied(k−1)`。两个普通邻居的使用价值可以均由同一条可见前车跟驰误差评价。分别记录所有可观测的实际损失和用于梯度的有效样本，并标记缺测。

对照 MATLAB 索引，循环在 `step=s` 读第 `s−1` 行状态，`U(s,veh)` 驱动车辆到第 `s` 行状态。因此这一次损失应配第 `s` 行独立观测，在整队状态都提交后统一形成评价，避免使用混合时标。原 `U(1,:)` 为预分配零，而初始实际转矩为平衡值。首个输入差要么使用有明确定义和记录的初始已执行命令，要么将首个输入变化项标为缺测，并在所有比较分支使用同一掩码。[初始状态](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPF.m:135>) · [仿真行号与输入](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPF.m:713>)

实现一个窗口重放入口，参数为起点快照、外生数据、窗口剂量和有效掩码。快照包含实际状态、假设轨迹、上一实际输入、求解器初值或内部记忆，以及适用的传感和安全状态。冻结外部报文、DPF/门控、可用性、外部绝对前车轨迹和同一份测量噪声。局部重放时，其他车对该车的输入取同一份记录。完整车队实验中，各车按其控制结果产生新的广播。**每个分支都用自己的自车状态重新生成相对雷达测量。** 标准一维雷达模型下，重构前车绝对位置等于固定外部位置加同一噪声。滤波器、感知外参或状态依赖测量存在时，按实际映射重放其记忆与导数。

基准分支先重现名义窗口的命令、执行输入、终端、记忆、损失和求解分支。再逐边扰动 `c±εe_j`，在合法域内部用式（38a）的中心差分。剂量边界采用可行单侧，记录方向符号。所有分支调用相同的控制、投影、移位和安全代码。窗口起点、外部数据和评分样本集固定。扰动导致模式变化时记录分支差异，在非光滑点只有与实际拟变更的剂量方向一致且验证可靠的一侧导数可用于该次变更。不能确认时冻结该边，保留左右两侧结果以供诊断。

**通过条件**为名义重放可重复、独立前车绝对重构在各分支一致，而自车变化能反映在相对跟驰误差中。到这里已可用差分定位错误，授权仍固定。

### E　接通逐拍方向 KKT 和完整窗口梯度

**所需输入**为 B 的终端修正分支、C 的解与执行记录、D 的差分基准。对本窗剂量求条件方向导数。新窗口保留全部物理和记忆数值，对新剂量的起点状态、起点假设轨迹和上一实际输入的方向置零。

1. 按式（11、12、14、20、32）求每边的 Running 显式混合偏导及修正终端全方向。`DyStar` 同时包含终端候选方向和本拍实际状态方向。其他随自车变化的可用参考，沿其实际生成链求导。
2. 在 `SolveValidatedDMPC` 内部 `run_attempt` 接收最终有效 `fmincon` 的第 5 个输出 `lambda`，保留 `eqnonlin/lower/upper` 与该次求解记录配对。只对正常优化解装配式（31）。在 `Ustar` 处求实际拉格朗日 Hessian。凝聚等式 Jacobian 三行为 `∂p_N/∂U`、`∂v_N/∂U`、`∂T_N/∂U−h′(v_N)∂v_N/∂U`。采用 `lb−U≤0,U−ub≤0` 时活跃盒对应 `−I,+I` 行。检查缩放后的驻点、原始/对偶可行性、互补、约束独立性和线性残差，复用一次分解求各边右端。建议首先用模型解析一阶 Jacobian 和对平滑拉氏梯度的受控数值差分原型校对 Hessian，再按耗时完善解析二阶项。近似拟牛顿矩阵需单独评估误差。[求解器输出接口](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Algorithm/SolveValidatedDMPC.m:108>)
3. 式（33）右端取 `−(Φ_c + Φ_x Sx + Φ_ya Sa + Φ_yStar DyStar)`。其中 `Φ_c` 固定修正终端。用本工程的凝聚等式 `[p_N−pStar,v_N−vStar,T_N−h(v_N)]` 时，终端参数块为 `[−I₂;0]`。式（11、12）的输出提取矩阵换成本拍同一 rollout 的 `∂y_s/∂U`。初态对终端约束和阶段目标的影响进入 `Φ_x`，修正映射的状态路径通过 `DyStar` 进入一次。保存全段 `DUstar`，首分量给出 `DuCmd`。上一实际输入只参与损失中的控制变化。
4. 按式（25a）或安全 QP 的活跃 KKT 得到 `DuApplied`。未覆盖取命令方向，固定饱和常数的稳定分支取零，状态相关安全上下界取该边界对状态及独立安全输入的方向导数。模式不明时记录原因。按式（34）用真实执行分支更新 `Sx_next=A·Sx+B·DuApplied`。
5. 按式（35、36、36a）把全时域控制方向移位，尾部取 `h′(vStar_T)·DvStar_T`，从 `Sx_next` 开始递推下一版假设轨迹方向。按式（37）组合 `k+1` 的误差方向和前后两拍实际输入方向之差，再按式（38）在有效窗口平均。标准雷达重放下独立前车绝对参考导数为零。
6. 检查式（40）KKT 残差、以 `uApplied` 预测的下一状态与实际下一状态之差、活跃模式和方向线性残差。某边的状态或记忆方向中断后，后续依赖该历史的方向也要标无效，直至可靠重建或新窗口重置。实际控制和可用性能记录照常保存。

**通过条件**为第 5 节用例 6–9。交付逐层误差表，使失败可定位到终端、主优化、安全执行、物理状态、广播记忆或损失。若 KKT 接口暂缺，完整闭环差分可作为离线参考实现，保留“方向 KKT 未完成”的状态。

### F　开启授权更新并完成实验

**所需输入**为通过 E 的固定窗口。窗口内锁存 `c`，门控和安全监督逐拍生效。建议以门控/观测模式变化样本作为新段首拍，在该拍控制前结算旧段。在 `k+1` 才发现的异常给触发样本显式有效标记并从下一可用状态重开。时间戳、截断原因和掩码必须可重放。

每个有效窗口按式（39）先取 `qSoft=sign(q)·max(|q|−tauQ,0)`，再取 `delta=clip(−alpha·qSoft,−deltaMax,+deltaMax)`，最后投影 `cNext=clip(c+delta,0,chiCap)`。不足最少有效样本数或方向无效时保持对应存储剂量。默认使用共同的有效样本集、同一分母和同一局部损失，失效边冻结。若另行报告逐边不同掩码，注明各自对应的条件损失。门控全窗为零且无其他授权路径时应保持剂量。门控恢复和零剂量右方向有效时可以重新增权。

**通过条件**为用例 10、两种拓扑的小规模端到端回归，以及第 6 节的实验报告。式（29）单边撤权收益只作可选离线抽样，不进入在线窗口结算。

## 4. 单拍调度顺序

下列伪代码可以用来逐项核对已有主循环的读写位置。每次完成第 `k` 拍转移并拿到第 `k+1` 拍独立观测后，再结算该转移的损失。

```text
打开窗口时保存起点快照，锁存本窗剂量，初始化各边方向
对每个采样时刻 k
    读取约定时间戳的报文、独立感知和 DPF，处理已知的模式边界
    为每辆车构建 wRun、wTer、Running 和终端候选
    求合格终端见证、主 DMPC 解和命令，经安全监督得到 uApplied
    从实际输入推进车辆，以实际下一状态开始移位 rollout，写入下一版广播
    获取 k+1 的独立评价参考，记录实际损失和各求解状态
    在同一批求解记录上计算终端、主 KKT、安全、状态、记忆及损失方向
    若窗口正常结束或被截断，则结算有效方向，提交下一窗口剂量
```

小规模调试时可以在窗末离线顺序处理本窗每拍的已存记录。做在线时序评测时，把计算耗时计入实际执行的位置，特别是窗末结算及活跃终端每边额外的修正求解。

## 5. 优先编写的可判定用例

| 编号 | 输入或操作 | 可直接判定的预期结果 |
|---|---|---|
| 1　双通道及门控 | 给一条边 `lambdaRun=0.8, lambdaTer=0.4, gate=1, c=0.5`，随后关门控 | 两权重先为 0.4、0.2，随后同拍均为 0。可观测边的 Fallback 系数从 `0.6·rhoSens` 变为 `rhoSens`，不可观测边不生成 Fallback |
| 2　终端融合和显式方向 | TPF 单位置分量，前车 Fallback 10、前车通信 14、前二车通信 22，两个 `lambdaTer·gate=1`，两剂量均为 0.5 | 分子 23，分母 1.5，候选 `46/3`。两条边的偏导依次为 `8/3` 和 `40/9`。两剂量皆 0 得 10，皆 1 得 18 |
| 3　信息源消失 | 分别测试零条普通边但有可信领航、前车雷达消失但通信仍在、仅剩不可观测边、通信缺失但雷达仍在 | 只有可信源时目标等于该源参考。雷达消失不再生成该源 Fallback。零独立锚点走显式降级。雷达可用且缺包时正常接管，无 NaN |
| 4　候选可达 | 初态 `T=h(v0)`，全段 `u=h(v0)` 位于输入盒，候选为 `(p0+N·Ts·v0,v0)` | 式（3）给出解析终点和零平衡残差。候选直接通过，见证回代通过。改变二级见证权重后修正终点一致 |
| 5　可解析的不可达候选 | 仅给终端模块设置 `N=1`，取用例 4 初态。把候选沿位置或速度移开 | 一拍输出独立于控制，平衡输入给出可行见证。任意候选均投影到唯一可达输出 `(p0+Ts·v0,v0)`。候选方向为零，初态方向一般非零。另以正常时域在可达边界比较联合扰动的单侧方向 |
| 6　主 KKT 及终端路径 | 选固定活跃集和非退化场景。分别只扰动 Running 权重、终端目标、初态、假设轨迹，再施加完整边方向 | 逐通道 `DUstar` 与重求主问题的差分一致。完整输出和各路径之和一致。关闭终端方向的消融在终端有影响的样本上产生可辨差别 |
| 7　实际执行及移位 | 三组样本分别覆盖无干预、固定盒饱和、随状态变化的安全边界，至少一组使 `uCmd ≠ uApplied` | `DuApplied` 分别服从命令、零、边界方向。核对实际 `x_next`、尾部平衡输入、下一版广播及各自方向。强制模式切换时保留实际结果并标记梯度状态 |
| 8　闭环损失与雷达 | 同一窗口在不同剂量下重放，固定上游绝对轨迹和噪声，评价同一可见前车 | 各分支重构的前车绝对参考一致。距离误差随自车变化。位置、速度、输入变化三个分项均可单独对照式（37） |
| 9　窗口数值对照 | 在稳定内点对每条边做多个尺度的 `ε` 扫描，边界做单侧，统一掩码和分母 | 报 `qKKT,qFD,ε`、绝对误差、归一化误差、分支签名、线性残差。用事先固定的绝对加相对容差验收。相邻步长应有稳定区，接近零的方向单独看绝对误差 |
| 10　更新与异常 | 构造死区内、超过正负阈值、达到边界、全窗关门、从零恢复、短窗和方向链中断 | 例如 `alpha=.2, tauQ=.1, deltaMax=.15, chiCap=1`。从 `c=.5` 输入 `q=1` 得 `.35`，`q=.05` 保持 `.5`，从 `c=0` 输入有效 `q=−1` 得 `.15`。短窗或失效边保持，其他可靠边按共同有效样本结算 |

用例 9 的容差写入测试配置。可用 `|qKKT−qFD| ≤ atol + rtol·max(|qKKT|,|qFD|)`，按已做的量纲归一化、求解精度及多步长差分稳定区标定，再用独立留出的窗口验收。每个被筛掉的窗口也计入分母报告有效率。单个最佳步长或单车名义轨迹不足以验收整个方法。

## 6. 实验、指标和发布判据

| 阶段 | 实验配置 | 必交结果 |
|---|---|---|
| 原工程回归 | 原 TPF、TPLF，在同一输入和求解器设置下比较改造前后原模式 | 运行命令、参数版本、旧模式误差、差异解释 |
| 最小闭环 | 覆盖零/一/两条普通入边与可信领航入口，测试正常通信、仅雷达、失去全部锚点、终端不可达、主求解失败、监督覆盖 | 逐拍权重、参考来源、终端候选/修正/见证、命令/实际输入、失败与恢复路径 |
| 消融 | 原 DPF 基线、Fallback-only、固定剂量、仅 Running 授权、双通道固定、双通道梯度更新、双通道但省略终端方向 | 用同一车型、外生序列与评分口径逐项比较。若“固定剂量”和“关闭更新”配置相同，合并说明。记录“仅 Running”对照中固定终端的具体规则 |
| 全车队 | TPF、TPLF，按原文评测规模 `Nveh≥20`。用同一批固定种子下，正常、丢包及已有的 FDI/缓慢漂移/组合异常记录。另列感知遮挡、制动与模型扰动 | 逐车及沿队列的车距/速度 RMS 与峰值、相邻车峰值放大、输入变化、最小间距、约束满足/备份触发、门控及授权响应。已标注样本才计算误报与漏报并说明正例口径 |
| 时延和数值可靠性 | 同一硬件、运行时、线程和求解器精度，测量正常、投影活跃、难解和窗口结算各类情况 | 每车每拍及整队耗时定义、分项中位数/P95/最大值、超过 `Ts` 的次数、主 KKT 分解次数、多右端及终端额外求解次数、重获终端见证率、安全集非空率、梯度有效率 |

先复现 15 车规模。`PlatoonParameter_15veh_T18.mat` 是本包唯一的车型参数文件。`MainComparison_Manifest_20veh.mat` 提供冻结场景，原加载器裁取前 15 车适用条目。独立的 V2.5 批处理需校验 `Mass,R,Ca,Tao` 长度和 `Torquebound` 的 `Nveh×2` 形状，按新车数挑选场景及生成元数据，填写第 16 辆起参数来源。若循环复用车型，逐车保存映射并标明其为构造车队。保留旧主入口的 15 车断言和原标注函数。新路径使用实际 `Nveh`。小规模夹具也走同一 V2.5 算法，避免被旧 TPLF 的 `Num_veh>=15` 分支切到另一种对齐或参数策略。[15 车参数断言](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/RunTPFTPLF15VehMainComparison.m:23>) · [冻结场景的前缀裁剪](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Parameters/LoadTPFTPLF15VehMainComparisonScenario.m:19>) · [旧结果的 15 车标注](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/Annotate15VehResult.m:21>) · [TPLF 小车队的对齐分支](<C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final/Simulation/SimulateTPLFProposed.m:309>)

Fallback-only 的零剂量工况在每个报告拓扑都独立检查。局部条件损失、下一窗实际性能、有限时域安全、无限时域递归可行性和车队串稳性分别报告。式（40）的数值门限只筛查梯度可靠性。引用式（41）的下降结论时，应具备同一光滑条件损失、经论证的逐分量误差界及步长条件。

发布时提交四项成果。

1. 原入口可运行的代码改动，以及真实文件与函数对照。
2. 能重现核心用例与基线的命令。建议在拟新增的 `tests/clga_v25` 中放 MATLAB 函数测试，从项目根执行 `SetupPaths; results = runtests('tests/clga_v25'); assertSuccess(results);`。逐步测试和正式批处理均调用同一组控制函数。
3. 配置、种子、选解规则和逐边梯度对照。
4. 两种拓扑的实验报告，写明失败样本、认证适用域及未验证项。

缺少安全证书、可靠投影分支或源码运行条件时，在对应成果上标清可验证到哪一步。

## 7. 可直接发给实施 agent 的任务

> 在 `C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final` 实施 `CLGA_V25_Method_Final.md` 的 V2.5 方法。先在 MATLAB + Optimization Toolbox 上运行本方案第 1 节的双拓扑无异常基线，记录环境、配置和首拍的输入/终端。基于 `SimulateTPF` 的 Proposed 路径与 `SimulateTPLFProposed` 接入同一套 A–C 模块，提交一个固定剂量、可回代见证且区分命令与实际输入的闭环。先验证前车与前二车的证据来源和门控，随后验证终端修正、主求解、安全执行。按 D、E 用真实控制路径逐拍重放，先定位每边 KKT 与多步长差分的首个不一致。第 5 节相关用例通过后才开启 F 的窗口更新。最后用独立结果目录交付旧模式回归、两种拓扑的消融和至少 20 车的扩展实验，逐项给出运行命令、源码位置、梯度误差、失效比例、最坏步耗时及安全证书适用条件。
