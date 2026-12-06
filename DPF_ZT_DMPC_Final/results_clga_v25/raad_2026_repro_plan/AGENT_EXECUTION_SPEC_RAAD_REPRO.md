# Agent 执行指令：独立复现 Gao et al. (IEEE IoT-J 2026, RAAD-DMPC) 并验证复现完成度

> 目标文献：J. Gao, Z. Peng, S. Jang, and C. Piao, *"Distributed MPC for Connected Vehicle Platoons With Communication-Reliability Awareness and Attention-Based Trajectory Fusion,"* **IEEE Internet of Things Journal**, vol. 13, no. 2, pp. 2799–2813, Jan. 15, 2026 (DOI: `10.1109/JIOT.2025.3630349`).  
> 本阶段唯一目标：**纯独立复现 RAAD-DMPC 原文算法，并在原文标准场景下完成定量与可视化保真度自检**，供审核完成度后再开展与 CLGA-ZT-DMPC 的横向对比。  
> 工作区根目录：`C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final`  
> MATLAB 调用：`& 'D:\matlabware\bin\matlab.exe' -singleCompThread -batch "..."`

---

## 一、绝对隔离红线（零修改既有代码与归档）

1. **严禁修改任何既有文件**：本任务为纯新增复现，**不得修改**仓库中任何已有 `.m` 文件（包括 `PlotFigures.m`、`ApplyOriginalAttack.m`、`SimulateTPF.m`、`SimulateTPLFOriginal.m`、`RunCLGA*.m`、`TestCLGAV25*.m` 等）以及任何既有结果目录（`paper_5fig_*`、`paper_unified_*`、`package*`、`round*` 等）。交付前必须执行 `git status --short`，确认已跟踪文件（tracked files）修改数为 **0**。
2. **全部新增文件严格限定于 3 个新建目录**：
   - 算法与仿真源码：`DPF_ZT_DMPC_Final/Comparison/RAAD_2026/`
   - 独立单元测试：`DPF_ZT_DMPC_Final/tests/raad_2026/`
   - 复现输出与报告：`DPF_ZT_DMPC_Final/results_clga_v25/raad_2026_repro/`

---

## 二、原文数学模型与精确参数规格（逐式复现）

### 1. 三阶非线性车辆动力学（原文 Eq. (1)–(3) & Table II）
- 离散状态方程（`\Delta t = 0.1\,\mathrm{s}`）：
  - `p_i^{t+1} = p_i^t + v_i^t \Delta t`
  - `v_i^{t+1} = v_i^t + (\Delta t / m_i) \cdot ( (\eta_i / R_i) T_i^t - C_{\mathrm{aero},i} (v_i^t)^2 - m_i g f_{\mathrm{roll},i} )`
  - `T_i^{t+1} = T_i^t - (\Delta t / \tau_i) T_i^t + (\Delta t / \tau_i) u_i(t)`
- 原文 Table II 全部 7 辆跟随车参数（`Veh0` 为领航车，`Veh1..Veh7` 为跟随车；扩展至 30 车时按原文 p. 2811 规定循环复用这 7 组参数）：
  - `m_veh = [1535.00, 1524.00, 1605.00, 1658.00, 1789.00, 1743.10, 1392.20]` (kg)
  - `tau   = [0.51, 0.75, 0.78, 0.70, 0.73, 0.72, 0.62]` (s)
  - `Caero = [0.99, 1.15, 1.17, 1.12, 1.13, 1.13, 1.06]` (`N·s²·m^-2`)
  - `Rrad  = [0.30, 0.33, 0.35, 0.32, 0.37, 0.37, 0.34]` (m)
- 通用物理参数（沿用原文引用的 [30] / Zheng et al. 标准值，并在报告中明示）：`\eta = 0.96`，`f_{\mathrm{roll}} = 0.01`，`g = 9.8\,\mathrm{m/s}^2`，加速度界 `a \in [-6, 6]\,\mathrm{m/s}^2` 对应转矩界 `u_{\min,i} = -6 m_i R_i / \eta`、`u_{\max,i} = 6 m_i R_i / \eta`。

### 2. 原文标准仿真场景（Section VI-B & VI-D, Eq. (50)–(51)）
- 时长与步长：`\Delta t = 0.1\,\mathrm{s}`，`N_p = 20`，`d_{\mathrm{des}} = 20\,\mathrm{m}`，`T_{\mathrm{sim}} = 50\,\mathrm{s}`（共 `501` 采样点）。
- 领航车初态与加速度（Eq. (50)）：`p_0^0 = 0\,\mathrm{m}`，`v_0^0 = 20\,\mathrm{m/s}`；
  - `a_0(t) = 0.6 \pi \cos(0.2 \pi (t - 3))`（`3 <= t <= 23`），其余时刻为 `0`（速度在 `[17, 23]\,\mathrm{m/s}` 间往复两周期后稳定于 `20\,\mathrm{m/s}`）。
- 跟随车初态（Section VI-B + Fig. 7 核对）：每辆跟随车施加 **`3 m` 向前位置扰动**，即 `p_i^0 = p_0^0 - i \cdot d_{\mathrm{des}} + 3`，`v_i^0 = 20\,\mathrm{m/s}`，`T_i^0 = u_{\mathrm{eq},i}(20)`（使得领航车参考间距误差 `p_0^0 - p_i^0 - i \cdot d_{\mathrm{des}} = -3\,\mathrm{m}`，与原文 Fig. 7 `t=0` 起点完全吻合！）。
- 拓扑：`m-PF`，8 车基准采用 `4-PF`（`\mathcal{I}_i = \{\max(0, i-4), \dots, i-1\}`）。
- 随机通信延迟模型（Eq. (51)）：
  `\tau_{c,j} = \mathbb{I}(r_j < 1 - P_j) \cdot \lfloor r'_j (\tau_{c,\max} + 1) \rfloor`，其中 `r_j, r'_j \sim \mathcal{U}[0,1)` 独立均匀采样，`\tau_{c,\max} = 10`（整数拍数；`t < \tau_{c,j}` 时滞后状态截断至初始时刻 `t = 0`）。必须固定随机种子（如 `seed = 42`）保证可复现，并额外做 **5 组随机种子（`seeds = [11, 22, 33, 42, 55]`）** 统计均值与标准差以消除偶然性。

### 3. V2X 链路传输成功概率 `\mathbb{P}_{\mathrm{succ}}(r)`（Eq. (14)–(18) & Fig. 6）
- 参数（Section VI-C）：`\mu_l = 35\,\mathrm{km}^{-2}`，`\lambda_v = 15\,\mathrm{km}^{-1}`，`(P_a)_{l_0} = (P_a)_{\tilde{l}_0} = 1`，`\alpha = 4`，主工况 `P_t = 23\,\mathrm{dBm}`、`\beta = -30\,\mathrm{dBm}`（灵敏度验证 `P_t \in \{-20, 0, 20, 23\}\,\mathrm{dBm}`）。
- 在 `P_a = 1` 下，Eq. (18) 退化为闭式 `\mathbb{P}_{\mathrm{succ}|r} = \mathcal{L}_{I|R}(s)`（`s = \beta r^\alpha / (P_t G_t)`）。因原文未明列天线增益 `G_t, g_t` 的具体常数且 Eq. (16) 存在符号笔误，须以 Eq. (14)–(15) 正确拉普拉斯变换为基础标定 `G_t, g_t`（并如实记录标定参数），使 `P_t = 23\,\mathrm{dBm}, \beta = -30\,\mathrm{dBm}` 曲线与原文 **Fig. 6**（`r = 0 \to 1.00`, `100\,\mathrm{m} \to \approx 0.92`, `200\,\mathrm{m} \to \approx 0.83`, `400\,\mathrm{m} \to \approx 0.68`, `600\,\mathrm{m} \to \approx 0.55`, `1000\,\mathrm{m} \to \approx 0.35`）高度一致，且随 `P_t` 增大单调升高、随 `r` 增大单调下降。

### 4. 注意力参考轨迹融合（Eq. (19)–(22) & Table IV）
- 特征向量：`f_{a,j} = [\mathbb{P}_{\mathrm{succ},j},\; \tau_{c,j},\; |p_j(t - \tau_{c,j}) - p_i(t)|]^\top`（`\tau_{c,j}` 为整数拍数，距离为米）。
- 注意力分数与数值稳定 softmax（**必须减最大值防 `exp` 溢出/下溢**）：
  `s_{a,j} = \alpha_a \mathbb{P}_{\mathrm{succ},j} - \beta_a \tau_{c,j} - \gamma_a |p_j(t - \tau_{c,j}) - p_i(t)|`，
  `\omega_{a,j} = \exp(s_{a,j} - \max_l s_{a,l}) / \sum_l \exp(s_{a,l} - \max_m s_{a,m})`。
  原文推荐权重（Table IV）：`(\alpha_a, \beta_a, \gamma_a) = (250, 17, 2)`。
- CV 外推（Eq. (21)）：
  `\hat{p}_j(k) = p_j(t - \tau_{c,j}) + v_j(t - \tau_{c,j}) \cdot (k + \tau_{c,j}) \cdot \Delta t`，`\hat{v}_j(k) = v_j(t - \tau_{c,j})`，`k = 0, \dots, N_p`。
- 融合参考轨迹（Eq. (22)）：
  `x_{\mathrm{fused}}(k) = \sum_{j \in \mathcal{I}_i} \omega_{a,j} (\hat{x}_j(k) - [d_{\mathrm{des}}|i - j|;\; 0])`。

### 5. 非线性 DMPC 优化问题（Eq. (25)–(32) & Algorithm 1）
- 代价函数（Eq. (26) + Table I 定义 `\|\Xi\|_W = \Xi^\top W \Xi`）：
  `J_i^t = \sum_{k=0}^{N_p-1} \left( (y_i^{p,k} - y_{\mathrm{fused},i}^k)^\top W_{Q,i} (y_i^{p,k} - y_{\mathrm{fused},i}^k) + W_{R,i} (u_i^k - u_{\mathrm{eq},i}(v_i^{p,k}))^2 + (y_i^{p,k} - y_i^{a,k})^\top W_{F,i} (y_i^{p,k} - y_i^{a,k}) \right)`。
  - **量纲修正必做**：原文 Eq. (26) 直接写 `u_i^k - f_{\mathrm{veh},i}(v)` 遗漏了转矩换算系数 `R_i / \eta_i`，复现中必须使用平衡转矩 `u_{\mathrm{eq},i}(v) = (R_i / \eta_i)(C_{\mathrm{aero},i} v^2 + m_i g f_{\mathrm{roll},i})` 并在报告中显式说明。
  - **权重透明标定**：原文未给出 `(W_Q, W_R, W_F)` 数值。请基于标准 DMPC 尺度（从 `W_Q = \mathrm{diag}(w_p, w_v), W_F = \mathrm{diag}(w_{fp}, w_{fv}), W_R = w_r`，如 `10 I_2, 10 I_2, 1` 起步）在原文 8 车 `4-PF`（`\tau_{c,\max}=10`）场景下完成一次合理标定，使 RAAD-DMPC 稳态与动态特性贴合原文 Fig. 7（非瞬态间距误差约 `\le 0.35\,\mathrm{m}`、CFI/CDC/CFC 量级合理），然后**锁定同一组 `(W_Q, W_R, W_F)` 贯穿全部方法对比（RAAD-DMPC、CV-DMPC、Table IV 消融与可扩展性测试），严禁按方法分别调权**！
- 约束（Eq. (27)–(32)）：动力学递推、`u_i^k \in [u_{\min,i}, u_{\max,i}]`、终端等式约束 `p_i^{p,N_p} = p_{\mathrm{fused},i}^{N_p}`、`v_i^{p,N_p} = v_{\mathrm{fused},i}^{N_p}` 及终端平衡转矩约束 `T_i^{p,N_p} = u_{\mathrm{eq},i}(v_{\mathrm{fused},i}^{N_p})`（匹配 Algorithm 1 Step 5 移位可行假设序列）。
- 求解器：MATLAB `fmincon`（`Tol = 1e-4`, `MaxIter = 2000`，建议提供解析目标梯度或高精度 SQP 以加速，并对比数值差分确保梯度一致；全程记录 `Exitflg` 与单步耗时）。

### 6. 原文三项评测指标（Eq. (46)–(49)）
- `CFI = \sum_{i=1}^{N} \frac{1}{K} \sum_{k=0}^{K-1} (|20 \Delta v_i^k| + |50 \Delta d_i^k|)`（其中 `\Delta d_i^k = p_i^k - p_0^k + i \cdot d_{\mathrm{des}}`、`\Delta v_i^k = v_i^k - v_0^k`，按原文 Section V-A 对领航车评估，且按步数均值对齐原文 Fig. 11 `31.60` 量级；同时计算相邻车距误差 RMS 供核查）。
- `CDC = \sum_{i=1}^{N} \frac{1}{K-1} \sum_{k=1}^{K-1} |a_i^k - a_i^{k-1}| / \Delta t`，其中 `a_i^k = (v_i^k - v_i^{k-1}) / \Delta t`。
- `CFC`：按 Eq. (48)–(49) 计算（`E_f = 32\,\mathrm{MJ/L}`，`\varepsilon_f = 6\times 10^{-3}`，明确记录动力总成/热效率系数 `\eta` 数值并保证全部对比方法一致）。

---

## 三、要求创建的源码模块与验证脚本

在 `DPF_ZT_DMPC_Final/Comparison/RAAD_2026/` 下实现清晰模块：
1. `RAADDefaultConfig.m`：集中管理 Table II 车辆参数、信道参数、注意力权重 `(250,17,2)`、锁定后的 `(W_Q, W_R, W_F)` 及求解器设置。
2. `RAADChannelSuccessProb.m`：实现 `\mathbb{P}_{\mathrm{succ}}(r; P_t, \beta)`，支持标量/向量输入。
3. `RAADAttentionFusion.m`：实现 Eq. (19)–(22) 特征构造、数值稳定 softmax 注意力权重、CV 外推与参考轨迹融合；支持可选 `mode = "attention"`（RAAD-DMPC）或 `"equal"`（等权 CV-DMPC 基线，用于严格控制变量对照）。
4. `RAADComputeMetrics.m`：实现原文 `CFI / CDC / CFC`（Eq. 46–49）及本项目通用跟踪/安全指标（`MaxAbsEd_Leader`, `MaxAbsEd_Adj`, `MinGap`, `SolverFailCnt`）。
5. `SimulateRAADDMPC.m`：核心闭环仿真器，按 Algorithm 1 推进，接口保持通用（支持指定 `N`, `mPF`, `Tsim`, `leaderProfile`, `delayModel` 或外部通信延迟/报文钩子，方便后续无缝接入 20 车攻击对比，同时保存 `Position, Velocity, Acc, Torque, U, time, Cost, Exitflg, attention_weights_hist, p_succ_hist, delay_steps_hist`）。
6. `RunRAAD2026Reproduction.m`：一键运行全部 4 项原文复现验证实验、生成验证图与数据 CSV、并写出完成度自评报告。
7. `tests/raad_2026/TestRAADDMPCReproduction.m`：独立单元测试套件（验证动力学单步精度、信道概率单调性与 Fig. 6 拟合误差、softmax 权重归一化/延迟单调衰减/极端分数不产生 NaN、CV 外推解析精度、Eq. (50) 领航车速度解析闭式验证、8 车短窗闭环可行性）。

---

## 四、必须完成的 4 项原文复现验证实验与验收交付

运行 `RunRAAD2026Reproduction()`，将全部数据、图件与报告输出至 `DPF_ZT_DMPC_Final/results_clga_v25/raad_2026_repro/`：

1. **实验 1：V2X 传输成功概率曲线复现（对标原文 Fig. 6）**
   - 绘制 `P_t \in \{-20, 0, 20, 23\}\,\mathrm{dBm}`、`r \in [0, 1000]\,\mathrm{m}` 的 `\mathbb{P}_{\mathrm{succ}}(r)` 曲线（`Fig_Repro_Fig6_ChannelReliability.png/.pdf`），并输出 `Channel_Fig6_Calibration.csv` 列出 `r = 0, 100, 200, 400, 600, 800, 1000\,\mathrm{m}` 的标定值与单调性校验。
2. **实验 2：8 车 `4-PF` 随机延迟主对照（对标原文 Fig. 7 vs Fig. 8 & Table III）**
   - 在完全相同的随机延迟序列下运行 **RAAD-DMPC (`(250,17,2)`)** 与 **CV-DMPC（等权无注意力）**（`T_{\mathrm{sim}} = 50\,\mathrm{s}, \tau_{c,\max} = 10`）；主种子 `seed = 42` 输出对标 Fig. 7 与 Fig. 8 的四联图（Velocity / Leader-ref Spacing Error / Acceleration / Position：`Fig_Repro_Fig7_RAAD.png`、`Fig_Repro_Fig8_CV.png`），并额外跑 **5 组随机种子**输出 `Repro_Table3_RAAD_vs_CV.csv`（汇报 CFI、CDC、CFC、相对改善百分比、最小车距、非正求解退出数）。
   - **复现完成度判据**：RAAD-DMPC 零碰撞、从 `-3 m` 扰动平滑收敛、非瞬态领航间距误差保持有界（对标原文约 `0.35 m` 量级），且在多组随机种子下 CFI/CDC/CFC 均稳定优于 CV-DMPC。
3. **实验 3：注意力权重消融验证（对标原文 Table IV）**
   - 在同一随机延迟种子下运行 Table IV 全部 4 组权重：`Proposed (250,17,2)`、`Reliability-Agnostic (0,17,2)`、`Delay-Agnostic (250,0,2)`、`Normalized (100,10,1)`，导出 `Repro_Table4_AttentionAblation.csv`，诚实对比复现趋势与原文 Table IV 的异同。
4. **实验 4：大规模车队可扩展性与最终有界性验证（对标原文 Fig. 13–14）**
   - 扩展至 **30 辆跟随车（共 31 车，`4-PF`, `\tau_{c,\max} = 19`, `T_{\mathrm{sim}} = 50\,\mathrm{s}`，循环复用 Table II 7 组参数）**，输出 `Fig_Repro_Fig13_Scalability30.png`（含领航与代表车速度/间距误差/位置轨迹与 `Veh30` 有界收敛曲线）及 `Repro_Scalability30_Summary.csv`（核验 0 碰撞、0 NaN/Inf、有界收敛）。
5. **单元测试与隔离审查**：
   - 运行 `runtests('tests/raad_2026/TestRAADDMPCReproduction.m')` 全部通过；
   - 逐张目视检查生成的全部 PNG（确认清晰无重叠、无裁切、物理趋势正确）；
   - 执行 `git status --short` 确认**零修改任何既有已跟踪文件**；
   - 在 `results_clga_v25/raad_2026_repro/RAAD_2026_REPRO_REPORT.md` 写出完整复现报告，**必须诚实列出**：(a) 原文缺失参数及我们的精确标定取值（`G_t/g_t`, `W_Q/W_R/W_F`, `\eta`, Eq. 26 量纲修正）；(b) 与原文 Fig. 6/7/8/13 与 Table III/IV 的逐项定量对比（含与原文的吻合点及客观差异说明）；(c) 单步求解耗时与 `Exitflg <= 0` 统计；(d) 一键复现命令。
