# CLGA V2.5 实验复现

已在 MATLAB R2025a 和 Optimization Toolbox 25.1 验证。优化求解和梯度验证依赖 `fmincon` 的约束乘子与 SQP 行为，GNU Octave 未作为兼容环境验证。

## 还原输入和实验数据

下列四个核心输入由仓库管理。使用归档数据重绘时，将 `paper_unified_20261202_repro_inputs.zip` 解压到仓库根目录，再将 `paper_unified_20261202_mat_data.zip` 解压到 `DPF_ZT_DMPC_Final/results_clga_v25`。两个压缩包位于本地 `release_packages`，也已上传到仓库的 [数据发布草稿](https://github.com/penlly1222/haoren/releases/tag/untagged-7b6e489f4dd78cf89713)。仓库维护者可以从草稿下载，公开发布后的下载入口为 [GitHub Releases](https://github.com/penlly1222/haoren/releases)。补充包内的 `CLGA_REPRO_SHA256.txt` 列出了相对路径与 SHA-256。

| 必需输入 | 用途 |
| --- | --- |
| `Parameters/PlatoonParameter_15veh_T18.mat` | 15 车车辆模型参数，也是生成 20 车参数的输入 |
| `Parameters/MainComparison_Manifest_20veh.mat` | 冻结攻击场景及 15 车前缀场景 |
| `Parameters/RiskFusion_v2_Calibration.mat` | DPF 标定参数 |
| `tests/clga_v25/fixtures/CLGAV25_RegressionWindows.mat` | 归档窗口与闭环重放回归 |

补充包还包含 S1/S2 分支诊断及图 5(b) 的历史固定间距碰撞对照。图 4–6 使用这些记录。正式实验压缩包提供 18 组 15 车和 14 组 20 车原始 MAT。历史 CSV 随 Git 检出，重新运行仿真时由对应实验入口生成。

## MATLAB 命令

在 `DPF_ZT_DMPC_Final` 目录执行。第二条命令读取归档数据，向一个独立目录导出 8 幅图的 `.fig`、`.png` 和 `.pdf`。

```matlab
SetupPaths
results = runtests('tests/clga_v25');
assertSuccess(results)

outputDir = fullfile(pwd, 'results_clga_v25', 'paper_reproduction');
RunCLGAV25PaperPipeline('paper_unified_20261202', true, outputDir);
```

如需重跑正式实验，使用一个新的运行标识。下面的命令运行两套实验，再出图。

```matlab
RunCLGAV25PaperPipeline('paper_rerun', false);
```

以下命令运行死区敏感性对照。每种 `tauQ` 包含 Running Only、No Terminal Gradient 和完整 CLGA 在 TPF、TPLF 下共六组结果。

```matlab
RunCLGAV25Ablation('ALL', 'paper_tau_sensitivity', false, 1e-5);
RunCLGAV25Ablation('ALL', 'paper_tau_sensitivity', false, 0);
```

`DeadzoneWinEdgeRate` 的分母是窗口结算时具有有限有效 KKT 梯度的边数。`Grad_MaxAbsQSoft` 统计软死区后的梯度大小。两类冻结计数按窗口记录的首次失效原因统计。阶段平均耗时和整步 P95 来自车辆步进记录，图中分别绘制这些量。

## 性能与消融对照

`CLGADefaultOptions('paper_formal')` 和 `CLGADefaultOptions("paper_formal")` 返回完整的归一化配置。需要按工况合并覆盖值的调用方可读取第二个输出，再由仿真按实际拓扑和车辆数完成归一化。

下面的代码在独立运行目录比较四种急刹工况配置。`terminalDiffMode` 的默认值为 `"strict_forward_consistent"`。解析模式只在 Layer-1 等式约束、互补性、曲率及线性残差检查通过时使用，否则记录拒绝原因并走严格方向差分。

```matlab
names = ["stress_strict", "stress_analytical", "stress_early", "stress_early_reset"];
analytical = struct('terminalDiffMode', "analytical_layer1_kkt");
early = analytical;
early.projectionLayer1EarlyStop = true;
early.projectionWarmStartWitness = true;
reset = early;
reset.resetWindowOnGradChainBreak = true;
sets = {struct(), analytical, early, reset};
for k = 1:numel(names)
    T = RunCLGAV25Platoon20Experiments('TPF', names(k), false, ...
        "Occlusion_Brake_Disturb", sets{k});
    writetable(T, fullfile(pwd, 'results_clga_v25', names(k), 'Metrics.csv'));
end
```

纯报文消融以有效报文为唯一准入信号。直接受攻击车按工况中至少一条入边曾发生攻击的接收车划分。分组间距 RMS 按固定参考间距计算，局部速度 RMS 使用直接前车速度。

```matlab
RunCLGAV25Platoon20Experiments('ALL', 'packet_gate_ablation', false, ...
    ["SlowDrift_Combined", "Formal_FDI_Mixed"], struct('admissionMode', "packet_gate_only"));
RunCLGAV25Platoon20Experiments('TPF', 'slowdrift_c1', false, ...
    "SlowDrift_Combined", struct('initialAuthorization', 1.0));
RunCLGAV25Platoon20Experiments('TPF', 'slowdrift_ds5', false, ...
    "SlowDrift_Combined", struct('d_s', 5.0));
```

比较改变 `d_s` 的工况时，跨工况损失使用固定标度的 `CommonTaskLoss_Fix20`。`MeanTaskLoss` 保留各工况实际用于学习的损失口径。
