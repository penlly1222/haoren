# CLGA V2.5 代码缺口补齐与最终复核

日期：2026-12-02  
项目：`DPF_ZT_DMPC_Final`  
依据：`CLGA_V25_Method_Final.md` 与 `CLGA_V25_Agent_Implementation_Plan.md`

## 本轮完成的代码修补

- `Algorithm/CLGADefaultOptions.m`：补齐安全配置边界校验。制动和扰动界必须是有限值；普通车辆速度模型不能配置未被动力学实现支持的有限速度下限；雷达模型速度域必须有限；前车滚阻和风阻上界须是非负有限标量。继续记录可选降级时距、观测缓存年龄和配置来源。
- `Algorithm/FilterCLGAInput.m`：安全域检查现在覆盖雷达速度误差区间上下界和整个前车/自车预测速度轨迹。任何观测或预测超出声明模型域、误差界无效或物理参数无效时，都转入未认证备份并标记梯度无效，不生成安全证书。失去独立观测后最多使用 5 拍缓存测量并按年龄传播；过期或无首测量时使用最大制动，同时明确标成 `unverified_no_lead_obs`。
- `Simulation/SimulateCLGAPlatoonCore.m`：安全滤波启用时，仿真开始前强制核验已知扰动、车队制动、滚阻和风阻是否落在认证配置内，即使可选扰动校验开关关闭也不能以错误边界发放证书。窗口模式签名包含可信 V0 来源，来源丢失或恢复时截断旧评价窗。为每辆车缓存最近一次独立前车测量及年龄，并记录当前观测、缓存观测和无观测状态。
- `Algorithm/ReplayCLGAWindow.m`：重放使用同一份缓存独立测量及其年龄，按测量误差界和最坏制动传播，避免重放时借用真实状态或丢失观测年龄。
- `Algorithm/StepCLGAVehicle.m`：把已验证的可行见证和缩放信息传给固定终端主问题重试；继续按实际执行输入推进状态和广播记忆。
- `Algorithm/SolveValidatedDMPC.m` 与 `Algorithm/BuildSolverDiagnostic.m`：固定终端目标的普通重试失败后，可以从已核验可行见证运行缩放 SQP 重试；输出仍按原物理单位重新核验等式、边界和 KKT 条件，并记录缩放重试与原单位乘子。
- `Algorithm/DifferentiateCLGAStep.m`：对 KKT 系统作对称对角平衡后复用分解求解多条边方向，并在主 DMPC 未最优或方向计划无效时跳过无意义终端方向差分；保留实际损失和无效原因。
- `Algorithm/ProjectCLGATerminal.m`：缓存完全相同的 rollout 输入，复用层一投影目标与平衡约束计算。
- `Algorithm/SummarizeCLGAExperimentMetrics.m`：CTH 间距误差使用每辆车每拍实际生效的时距；报告有效边分母与计数。关闭梯度时梯度有效率输出 NaN，和“启用后有效率为 0”区分。
- `Simulation/RunCLGAV25Round2Experiments.m` 与 `tests/clga_v25/TestCLGAV25Round2Regressions.m`：保留可复现实验入口并扩充失效反例、边界正例、来源切窗、缩放求解、KKT/FD、缓存观测和指标口径回归。

没有新增 MATLAB 源文件。新增的唯一测试夹具是 `tests/clga_v25/fixtures/CLGAV25_RegressionWindows.mat`，压缩保存 8 份历史来源的回归窗口，使测试可在不复制整批历史运行目录的干净副本中执行。

## 验证结果

测试与兼容性：MATLAB 完整 `tests/clga_v25` 共 33/33 通过；最后安全边界配置改动后，定向安全回归 1/1 通过。旧入口 TPF/TPLF 各 11 个 MAT 字段对改造前基线逐项完全一致，共 44/44。完整测试与旧模式对照分别见 `FinalSource_AllTests.csv`、`legacy_regression/LegacyExact44.csv`。

所有车队工况均为 20 车、`Ts=0.1 s`、`Np=20`、`d=20 m`、18 秒。`FinalRound10Comparison.csv` 给出完整逐组指标。

| 工况 | TPF 最小间距 | TPLF 最小间距 | 主要结果 |
|---|---:|---:|---|
| 原公式固定间距，`h=0,c=0` | **−45.9888 m，碰撞** | 19.8029 m | TPF 首次碰撞在 MAT 第 112 行、V12；安全集判空 255 次；求解失败/回退 0/0。速度域外计数 0，普通前车包络违规 0。 |
| 自动降级时距，`h=0.8 s,c=0` | 19.8029 m | 19.8029 m | 两拓扑均无碰撞、求解失败或回退；自动时距扩展各有 3420 个车辆拍生效。 |
| 通信关闭再恢复 | 14.1027 m | 19.8029 m | 两拓扑均无碰撞、求解失败或回退；恢复使用 0.8 秒时距渐变，TPF 共 893 个车辆拍生效。 |
| 急刹、扰动、V8 前车雷达遮挡 | 13.6392 m | 16.8033 m | 两拓扑均无碰撞、求解失败或回退；每种拓扑有 5 拍使用缓存观测，另有 5 拍无有效观测并进入“未认证最大制动”。 |
| 同一压力下动态授权 | 14.6959 m | 19.1542 m | 两拓扑均无碰撞、求解失败或回退；TPF 逐边有效 4999/6660（75.06%），更新 77/371 窗；TPLF 有效 5816/6660（87.33%），更新 74/361 窗。 |

`h=0.8 s` 结果是显式的自动时距降级分支；原公式 `h=0` 的 TPF 零授权工况仍失败。不能用自动时距数据替代原方法基线的安全结论。雷达完全缺失且缓存超过 5 拍时，代码不声称安全已认证；本轮压力轨迹虽未碰撞，这 5 拍仍属于未认证区间。

终端与梯度数值：全程终端 rollout 缓存前后，固定授权整队 16 个字段、动态授权整队 18 个字段完全相同；分别覆盖 1157 和 1330 次活动投影。3 个困难投影快照的终端输出、见证、目标、分支、求解退出状态及起点均完全相同；层一中位时间由 0.754/0.800/0.801 秒降至 0.626/0.646/0.657 秒。活动投影窗口 FD 在 `epsilon=1e-4` 的最大绝对误差为 `2.87e-7`。大 `Qfb` 条件下，原 KKT 条件数约 `1.40e13` 与 `6.66e13`，平衡后为约 `1.69e3` 与 `8.11e3`；4 条边的闭环 FD 分支一致，`epsilon=1e-3` 最大绝对误差 `5.22e-6`。数据见 `ProjectionOnlineFullExact.csv`、`ProjectionDynamicFullExact.csv`、`fixture_step4_cached/ActiveProjectionWindowFD.csv`、`h0_calibration/KKT_FD_Validated.csv`。

实时性仍不合格：最终 TPF 动态压力回归的 180/180 个整队采样步都超过 `Ts=0.1 s`，最长约 33.17 秒；TPLF 动态最长约 1.54 秒。当前完整实现不能作为 100 ms 控制周期的实时实现。

## 尚未关闭的项目缺口

1. 默认固定间距公式的 20 车 TPF 零授权基线会碰撞。最终源码下首次碰撞位于 MAT 第 112 行/V12，最小间距 −45.9888 m；255 次空安全集由紧急最大制动处理，但无法挽救该轨迹。修改 `Qfb` 的探索参数可改善无急刹工况，却没有通过强制动工况，因此没有把实验权重写入默认配置。
2. 独立观测长期缺失时只能最大制动并明确报告未认证；要获得连续认证，需要有可验证的传感器恢复/冗余观测策略或新的可证明备用安全控制器。
3. 计算时间超过采样周期；缓存和 KKT 平衡改善了数值稳定性及部分投影时间，但离实时目标仍有较大差距。
4. 本轮实验不能证明无限时域递归可行性、车队鲁棒不变性或 String Stability；单随机种子和有限故障组合也不能替代多种子、噪声/参数不确定性与完整故障矩阵评估。

## 复现命令

在 MATLAB 中运行：

```matlab
cd('C:/Users/penlly/Desktop/DMPCzt2/DPF_ZT_DMPC_Final');
SetupPaths;
t = runtests('tests/clga_v25'); assertSuccess(t);
RunCLGAV25Round2Experiments("round10_reproduce", "R10_TPF_H0");
RunCLGAV25Round2Experiments("round10_reproduce", "R10_TPLF_H0");
RunCLGAV25Round2Experiments("round10_reproduce", "R10_TPF_C0");
RunCLGAV25Round2Experiments("round10_reproduce", "R10_TPLF_C0");
RunCLGAV25Round2Experiments("round10_reproduce", "R10_TPF_RECOVERY");
RunCLGAV25Round2Experiments("round10_reproduce", "R10_TPLF_RECOVERY");
RunCLGAV25Round2Experiments("round10_reproduce", "R10_TPF_STRESS");
RunCLGAV25Round2Experiments("round10_reproduce", "R10_TPLF_STRESS");
RunCLGAV25Round2Experiments("round10_reproduce", "R10_TPF_DYNAMIC");
RunCLGAV25Round2Experiments("round10_reproduce", "R10_TPLF_DYNAMIC");
```

源码、校准参数、方法文件、实施方案及 8 个历史夹具来源的 SHA-256 清单分别为 `ProjectSources_SHA256.csv` 与 `FixtureSources_SHA256.csv`。本轮实验结果、MAT、CSV 和日志均存放在 `results_clga_v25/round10_final_20261202` 与 `results_clga_v25/round10_20261202_completion`。
