# 对比文献评估与复现方案：Gao et al. (IEEE IoT-J 2026, RAAD-DMPC)

> 目标对比文献：J. Gao, Z. Peng, S. Jang, and C. Piao, *"Distributed MPC for Connected Vehicle Platoons With Communication-Reliability Awareness and Attention-Based Trajectory Fusion,"* **IEEE Internet of Things Journal**, vol. 13, no. 2, pp. 2799–2813, Jan. 15, 2026 (DOI: `10.1109/JIOT.2025.3630349`).  
> 生成日期：2026-12-05  
> 工作区：`C:\Users\penlly\Desktop\DMPCzt2\DPF_ZT_DMPC_Final`

---

## 一、适配性评估结论：**非常适合作为核心前沿对比基线，但必须精准定位**

### 1. 高度契合的 4 个理由
1. **发表时间与期刊档次极佳**：2026 年 1 月最新 *IEEE IoT-J*，代表“通信可靠性感知 + 注意力动态加权 DMPC”方向的最新 SOTA，能显著提升相关工作与实验对比的时效性。
2. **动力学与控制架构 100% 同源**：原文 Eq. (1)–(3) 采用与本项目完全一致的三阶非线性纵向动力学模型（质量、传动效率、轮胎半径、空气阻力、滚动阻力、执行器滞后 `\tau_i`），且同样使用固定车距 `d_des = 20 m`、采样周期 `\Delta t = 0.1 s`、预测时域 `N_p = 20`、初速 `v_0 = 20 m/s` 和 MATLAB `fmincon` 分布式求解，物理底层无需任何近似换算。
3. **机制形成精准“思想对位”**：
   - **RAAD-DMPC**：利用 V2X 通信链路成功概率 `\mathbb{P}_{\mathrm{succ},j}`、通信延迟 `\tau_{c,j}` 和报告间距 `\|p_j - p_i\|`，通过 softmax 注意力动态计算邻居融合权重 `\omega_{a,j} \in (0,1)`（`\sum \omega_{a,j}=1`），再由 CV 外推构造参考轨迹并求解带终端等式约束的 DMPC。
   - **CLGA-ZT-DMPC（本文）**：通过闭环任务损失对连续授权的全方向 KKT 敏感度梯度 `\widehat{q}_{ij}[m]` 在线调节邻居授权 `c_{ij}`，并配备两阶段可达终端投影与短时域安全滤波。
   - 二者都在做“邻居信息连续动态加权”，但前者是**链路层可靠性驱动（开环于控制任务损失）**，后者是**闭环控制损失梯度驱动 + 可达/安全硬保障**，科学对比极其鲜明。
4. **拓扑原生兼容**：原文采用 `m-PF` 拓扑，本项目 `TPF` 即 `2-PF`（`m=2`）特例，可原生直接对比。

### 2. 必须提前规避的审稿风险（公平性定位）
- 原文核心针对**随机通信延迟与丢包**，未专门设计针对恶意 FDI / 隐蔽慢漂移的防篡改机制。
- **正确定位方式（杜绝“跨场景不公平碾压”质疑）**：
  - 在**纯丢包工况（`PacketLoss`）**下先验证 RAAD-DMPC：此时链路延迟 `\tau_{c,j}` 增大，RAAD-DMPC 的注意力减权（`-\beta_a \tau_{c,j}`）与 CV 外推能有效发挥设计效能、明显优于 `Original DMPC`，借此证明我们的复现**严格忠实且公平**；
  - 再转入**隐蔽慢漂移 + 丢包 + FDI 复合工况（`SlowDrift_Combined`）**：揭示“链路层及时且高可靠（`\tau_{c,j}=0, \mathbb{P}_{\mathrm{succ}}\approx 0.96`）但报文内容已被语义篡改”时，纯通信可靠性注意力机制无法识别载荷投毒且缺乏终端可达性修正，从而自然论证本文**闭环控制梯度授权与终端/安全护栏**的不可替代性。

---

## 二、精读原文发现的 4 处复现细节与透明标定方案

| # | 原文位置 | 发现的具体细节/缺失项 | 严谨复现与标定处理 |
|---|---|---|---|
| 1 | Eq. (16)–(18), Fig. 6 | 原文给出 `\mu_l=35\,\mathrm{km}^{-2}, \lambda_v=15\,\mathrm{km}^{-1}, P_a=1, \alpha=4, P_t=23\,\mathrm{dBm}, \beta=-30\,\mathrm{dBm}`，但未列出天线增益 `G_t, g_t` 的数值（且 Eq. (16) 存在符号笔误）；好在 **Fig. 6 直接给出了 `P_t=23 dBm, \beta=-30 dBm` 下的完整 `\mathbb{P}_{\mathrm{succ}}(r)` 曲线** | 在 `P_a = 1` 下，Eq. (18) 退化为闭式 `\mathbb{P}_{\mathrm{succ}|r} = \mathcal{L}_{I|R}(s)`；按 Eq. (14)–(16) 解析积分实现，并标定 `G_t / g_t` 使其与原文 Fig. 6（`r=0..1000 m`, `r=100 m \approx 0.92`, `r=400 m \approx 0.68`, `r=1000 m \approx 0.35`）误差 `< 1%`，记录校准校验曲线与误差表 |
| 2 | Eq. (19)–(22), Table IV | 注意力权重原文 Table IV 明确给出 `(\alpha_a, \beta_a, \gamma_a) = (250, 17, 2)`，结合 Eq. (21) `(k+\tau_{c,j})\Delta t` 与 Eq. (51) 确认 `\tau_{c,j}` 为**整数拍数**，`\|p_j - p_i\|` 为**米**；但原文仅用于 `m-PF`，若原样套用至 `TPLF`（领航车距离 `20i` 达 `400 m`），`-\gamma_a \|p_0-p_i\|` 达 `-800` 会使领航车权重退化为 `0` | **TPF（2-PF）严格按原文 Eq. (19)–(22) 与 `(250, 17, 2)` 原样实现**；TPLF 若纳入对比，同样严格按公式执行并在文中注明“原文为 `m-PF` 架构，远距领航边在 `-\gamma_a\|p_0-p_i\|` 下权重自动趋零”，不私自魔改原文公式 |
| 3 | Eq. (26) | 原文未给出 DMPC 权重矩阵 `W_{Q,i}, W_{R,i}, W_{F,i}` 的具体数值；且 Eq. (26) 存在笔误，直接用 `u_i^k - f_{\mathrm{veh},i}(v_i)` 混淆了转矩（`N·m`）与阻力（`N`）量纲 | (a) 量纲必须修正为平衡转矩 `u_{\mathrm{eq},i}(v) = (R_{\mathrm{rad},i}/\eta_{\mathrm{veh},i}) f_{\mathrm{veh},i}(v)`（与原文动力学 Eq. (1) 及 Zheng et al. 一致）；<br>(b) 权重取与 Zheng et al. / 本项目同源的 `W_{Q,i}=10 I_2, W_{F,i}=10 I_2, W_{R,i}=1`（并在原文 8 车随机延迟基准上先做自检：若需要微调权重以复现原文 Fig. 7 水平，须在报告中固定并公开唯一权重组，严禁按测试集调参） |
| 4 | Eq. (21), (31), Alg. 1 | RAAD-DMPC 只使用最近收到的状态 `(p_j(t-\tau_{c,j}), v_j(t-\tau_{c,j}))` 做恒速（CV）外推生成 `x_{\mathrm{fused}}(k)`，并施加硬终端等式约束 Eq. (31) `y_i^{p,N_p} = y_{\mathrm{fused},i}^{a,N_p}`（无终端可达投影与安全滤波）；丢包时将有效包龄 `packet_age` 映射为通信延迟 `\tau_{c,j}` | 严格按 Algorithm 1 与 Eq. (21)–(31) 实现：丢包区间 `packet_received==0` 时 `\tau_{c,j} = \mathrm{packet\_age}` 且使用最近成功接收状态做 CV 外推；正常接收（含慢漂移/FDI）时 `\tau_{c,j} = 0` 且基于收到报文头部 `(p_j, v_j)` 做 CV 外推；终端等式约束采用与 `Original DMPC` 一致的平衡转矩终端条件，记录所有 `Exitflg <= 0` 与最小车距 |

---

## 三、分阶段复现与对比实施方案

### Phase 1：独立模块化实现 RAAD-DMPC（不触碰任何既有核心代码与归档）
在 `DPF_ZT_DMPC_Final/Comparison/` 下新增 3 个高内聚文件：
1. `Comparison/RAADChannelSuccessProb.m`：实现 Eq. (14)–(18) 的 V2X 链路成功概率 `\mathbb{P}_{\mathrm{succ}}(r)`（`P_a=1, \alpha=4, P_t=23\,\mathrm{dBm}, \beta=-30\,\mathrm{dBm}`），内置与原文 Fig. 6 典型距离点（`0, 100, 200, 400, 600, 800, 1000 m`）的一致性自检。
2. `Comparison/RAADAttentionFusion.m`：严格按 Eq. (19)–(22) 计算特征 `f_{a,j}`、softmax 注意力权重 `\omega_{a,j}`（默认 `(250, 17, 2)`）、CV 外推 `\hat{x}_j(k)` 与融合轨迹 `x_{\mathrm{fused}}(k)`；支持传入任意有效邻居集 `\mathcal{I}_i` 与包龄延迟 `\tau_{c,j}`。
3. `Comparison/SimulateRAADDMPC.m`：严格按 Algorithm 1 与 Eq. (25)–(32) 实现非线性 DMPC 闭环仿真（复用本项目 `VehicleDynamics.m`、`LeaderReference.m`、`BuildAttackSchedule.m`、`ApplyOriginalAttack.m`），支持 8 车原文复现自检与 20 车本项目标准工况（`NoAttack`、`PacketLoss`、`SlowDrift_Combined`、`Formal_FDI_Mixed`），保存与本项目完全一致的 MAT 结构（含 `Position, Velocity, Torque, U, time, Exitflg, Cost, attention_weights_hist, p_succ_hist, comm_delay_hist, attack_effective_type_history` 等）以支持 `SummarizeCLGAExperimentMetrics` 无缝评测。

### Phase 2：复现保真度自检（必须先通过“原文风格 + 丢包公平性”闸门）
在对比我们的方法前，先运行 2 项独立的复现可信度自检（输出至 `results_clga_v25/raad_comparison_20261205/validation/`）：
1. **原文基准校验（8 车, 4-PF, `\tau_{c,\max}=10`, Eq. (50) 领航加减速, Table II 车辆参数）**：
   - 核验无碰撞、间距误差收敛有界（对标原文 Fig. 7 约 `0.35 m` 量级）、CFI/CDC/CFC 合理且明显优于 CV-DMPC（无注意力等权融合），确保我们没有写错 RAAD-DMPC 的核心机制。
2. **本项目 20 车无攻击 & 纯丢包公平校验（`N=20, TPF, NoAttack` 与 `PacketLoss`）**：
   - 验证 `NoAttack` 下稳定跟踪、零碰撞、零求解失败；
   - 验证 `PacketLoss` 下注意力权重 `\omega_{a,j}` 在丢包边包龄增长时确实自动下调并切换至可靠邻居，对比 `Original DMPC` 展现真实的抗丢包收益。

### Phase 3：20 车同口径正式对比实验（`results_clga_v25/raad_comparison_20261205/`）
复用归档 `paper_unified_20261202_platoon20/PlatoonParameter_20veh_T18_Constructed.mat` 与完全相同的攻击日程（硬断言 20 车参数与攻击注入误差 `< 1e-12`），运行：
1. **核心复合工况（`SlowDrift_Combined`，TPF + TPLF，2 组）**：与 `Original DMPC`、`Fixed authorization (C)`、`CLGA-ZT-DMPC (D)` 同台对比；
2. **纯丢包公平对照（`PacketLoss`，TPF，1 组）**（对照归档 `N20_TPF_PacketLoss.mat`）+ **混合 FDI 对照（`Formal_FDI_Mixed`，TPF，1 组）**（对照归档 `N20_TPF_Formal_FDI_Mixed.mat`）。

所有运行统一计算两套指标：
- 本项目主指标：`Ed_RMS, Ev_RMS, DeltaU_RMS, J_fix20 (×10^-3), MaxAbsEd, MaxAbsEv, MinSpacing_m, SolverFailCnt`；
- 原文辅助指标（仅在对比表/补充段给出，照顾审稿人视角）：`CFI, CDC, CFC`（按原文 Eq. (46)–(49) 精确计算）。

### Phase 4：图表接入策略（按实测数据决定，绝不破坏现有五图极简美感）
- **表格接入（必做）**：在 Table II 新增 `RAAD-DMPC (Gao et al., 2026)` 对照行（含 `SlowDrift_Combined` 指标，并在补充小表/注脚汇报 `PacketLoss` 公平校验结果与 `CFI/CDC/CFC`）。
- **Fig. 1 接入（按实测尺度闸门决定）**：
  - 若实测 `RAAD-DMPC` 在 `SlowDrift_Combined` 下的峰值与 `Original DMPC`（`3.74 m / 2.48 m`）处于同一量级（例如 `1.0–4.5 m`），则可将 `RAAD-DMPC` 作为第 4 条曲线（青绿点划线 `-.`）干净加入 Fig. 1（或替换/并列呈现）；
  - 若 `RAAD-DMPC` 因 CV 外推放大 `+3 m/s` 速度 FDI 导致峰值飙升（如 `> 8 m` 甚至发散），则**保持 Fig. 1 为当前极简三线图**，将 RAAD-DMPC 完整数值与崩溃/失稳诊断放入 **Table II（及正文讨论）**，避免撑爆 Fig. 1 纵轴。
- **回归测试**：新增单元测试核验 `RAADChannelSuccessProb`（单调性 + Fig. 6 校准误差）与 `RAADAttentionFusion`（`\sum \omega_{a,j}=1`、延迟增大权重单调下降、CV 外推公式精度）。
