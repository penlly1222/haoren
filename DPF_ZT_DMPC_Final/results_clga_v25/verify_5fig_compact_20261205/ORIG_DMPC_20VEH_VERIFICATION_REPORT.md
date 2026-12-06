# 20 车原始 DMPC 补跑与 Fig. 1 / Table II 升级独立核验报告

> 核验日期：2026-12-05  
> 被核验交付目录：`DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_compact_20261205/`  
> 对照执行规范：`DPF_ZT_DMPC_Final/results_clga_v25/paper_5fig_compact_plan_20261205/AGENT_EXECUTION_SPEC_20VEH_ORIG_FIG1.md`  
> 总体结论：**全部 7 条强制验收红线独立核验通过（PASS）**，三线版 Fig. 1 视觉说服力显著提升且零瑕疵。

---

## 1. 独立零信任 20 车 Original DMPC 物理口径与攻击注入复核

不调用被测审计脚本，直接独立读取 `original_dmpc_n20/N20_{TPF,TPLF}_SlowDrift_OriginalDMPC.mat` 与归档 `CLGA`（D 组）、`Table2_20Veh_Attack_And_ABCD.csv` 交叉比对：

| 拓扑 | 20 车参数差 | 攻击历史逐拍一致 | 慢漂移注入最大差 (`6←4`, `14←12`) | 丢包异常 (`10←9`) | 混合 FDI 偏置差 (`18←17`) | NaN/Inf | `max\|e_d\|` (m) | `max\|e_v\|` (m/s) | 最小车距 (m) | 非正退出 | Table II 误差 | `Updated edges` 为 `--` |
|---|---:|:---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|:---:|
| **TPF** | `0` | 是 | `1.388×10^-14` | `0` | `0` | `0` | `3.7445` | `2.8558` | `16.256` | `59` | `1.243×10^-14` | 是 (`NaN`) |
| **TPLF** | `0` | 是 | `1.388×10^-14` | `0` | `0` | `0` | `2.4839` | `1.8474` | `17.516` | `27` | `5.329×10^-15` | 是 (`NaN`) |

- 确认 `Original DMPC` 相对 `CLGA-ZT-DMPC` 的统一任务损失高出 **8.5 倍（TPF：`11.310` vs `1.337 ×10^-3`）** 和 **20.5 倍（TPLF：`5.158` vs `0.251 ×10^-3`）**；
- 确认 `ApplyOriginalAttack.m`、`SimulateTPF.m`、`SimulateTPLFOriginal.m` 的 `git diff` 严格向后兼容，原 `mixed / data_bias / physics_envelope / none` 位级不变。

---

## 2. 独立 `openfig` 图元、视觉审查与规范复核

- **Fig. 1 独立 `openfig` 反查**：
  - `Panels = 4`、`Insets = 0`；
  - 全部 12 条曲线（`Original DMPC / Fixed / CLGA` × 4 子图 × 181 拍 = 2,172 采样点）与源 MAT 比对 `MaxAbsDiff = 0`（含攻击带顶点共 `2,220` 核验点，与 `Figure5_Compact_DataChecks.csv` 一致）；
  - `Bold = 0`、`BoxLeg = 0`、`VGrid = 0`、`NonTimes = 0`；
  - PNG 尺寸 `2079×1134`（300 DPI 下严格 `17.6×9.6 cm`），PDF 含矢量字体且无光栅图像；
  - 全部 `tables/` 与 `COMPACT_5FIG_DELIVERY_REPORT.md` 禁用术语计数为 `0`。
- **Fig. 1 PNG 逐像素目视复查**：
  - 三线视觉层次分明：`(a)(c)` 清晰呈现 `Original DMPC` 两次 2.2–3.7 m 剧烈失稳峰，同时在 12–18 s 仍可清晰辨认红虚线（`Fixed`）位于蓝实线（`CLGA`）上方；`(b)(d)` 完整展现 `Original DMPC` 在攻击期剧烈速度振荡而被 `CLGA` 稳态压制的对比；
  - 顶部 1×4 无框图例单行居中、无换行无挤压，行间 `(a)(b)` 留白均衡，无任何裁切或文字重叠。

---

## 3. 回归验证与只读归档保护

- **现场实跑 3 项核心回归**：
  - `testOriginalAttackSlowDriftParity`：`Passed = true` (`0.68 s`)
  - `testPaper5FigPlotDispatchAndRealizedUpdateCount`：`Passed = true` (`0.82 s`)
  - `testPaper5FigCompactDispatchAndStyleAudit`：`Passed = true` (`57.18 s`)
- **全量回归明细**：`RegressionTests_Compact.csv` 记录全部 **42/42 通过**（0 失败，0 未完成）。
- **只读保护**：`git status --short` 确认受保护历史目录（`paper_5fig_20261205`、`paper_5fig_ieee_20261205`、`paper_unified_20261202*`、`package2_20261204`、`package3_20261204`、`round3_20261130`、`round10_final_20261202`）与既有旧绘图脚本时间戳与内容均 **0 变更**。
