# CLGA-ZT-DMPC paper tables

Table II isolates A vs B under packet-only admission. B minus A task loss [TPF drift, TPF FDI, TPLF drift, TPLF FDI] = [3.54964421e-05, -0.0030990191, 5.39326091e-05, -0.00198041912].

Table III records the timing source of each row. Measured stress P95 exceeds the 100 ms sample interval.

## Table I. Benchmark and ablation

| Label | Ed_RMS | Ev_RMS | DeltaU_RMS | CommonTaskLoss_Fix20 | UpdatedWinCnt |
| --- | --- | --- | --- | --- | --- |
| TPF_Original_DMPC | 0.218951645 | 0.473631239 | 432.026179 | 0.0209095636 | NA |
| TPF_Zhang_2025 | 0.185478565 | 0.265165029 | 672.024071 | 0.0499227172 | NA |
| TPF_Legacy_DPF | 0.0391516882 | 0.11588196 | 118.117029 | 0.00148382265 | NA |
| TPF_Fallback_Only | 1.16273437 | 1.00880714 | 12.3433908 | 0.00495023421 | 0 |
| TPF_DualChannel_Fixed | 0.110079918 | 0.523587985 | 54.6112953 | 0.00079383278 | 0 |
| TPF_RunningOnly_Update | 0.0389916647 | 0.115144001 | 119.300161 | 0.00151130238 | 0 |
| TPF_DualChannel_NoTermGrad | 0.110079918 | 0.523587985 | 54.6112953 | 0.00079383278 | 0 |
| TPF_DualChannel_NoDirGrad | 0.0697275548 | 0.370424525 | 80.0259141 | 0.000868054539 | 182 |
| TPF_DualChannel_Update | 0.109133103 | 0.521582681 | 52.2257809 | 0.00075608697 | 60 |
| TPLF_Original_DMPC | 0.13424444 | 0.18110088 | 248.200467 | 0.00710911337 | NA |
| TPLF_Zhang_2025 | 0.185478565 | 0.265165029 | 672.024071 | 0.0499227172 | NA |
| TPLF_Legacy_DPF | 0.0247166375 | 0.0872026482 | 61.728442 | 0.000428459258 | NA |
| TPLF_Fallback_Only | 0.223205868 | 0.200839492 | 23.2853363 | 0.00025661293 | 0 |
| TPLF_DualChannel_Fixed | 0.0230779462 | 0.112264199 | 39.3208969 | 0.000194755896 | 0 |
| TPLF_RunningOnly_Update | 0.024717052 | 0.0872028814 | 61.715075 | 0.000428293491 | 0 |
| TPLF_DualChannel_NoTermGrad | 0.0230779462 | 0.112264199 | 39.3208969 | 0.000194755896 | 0 |
| TPLF_DualChannel_NoDirGrad | 0.0270880049 | 0.102465233 | 49.9787707 | 0.0003009138 | 126 |
| TPLF_DualChannel_Update | 0.0227553461 | 0.112219473 | 38.7269606 | 0.000189253871 | 19 |

## Table II. Factorial authorization and admission

| Group | Topology | Scenario | Ed_RMS_AttackedVeh | Ed_RMS_HealthyVeh | Ev_Local_RMS | CommonTaskLoss_Fix20 | RealizedUpdateEdges |
| --- | --- | --- | --- | --- | --- | --- | --- |
| A | TPF | SlowDrift_Combined | 0.481187776 | 0.165461812 | 0.234734535 | 0.00513503068 | 0 |
| A | TPF | Formal_FDI_Mixed | 0.250533126 | 0.204993254 | 0.249012361 | 0.00934473947 | 0 |
| A | TPLF | SlowDrift_Combined | 0.291460635 | 0.0892955148 | 0.140852414 | 0.0028096752 | 0 |
| A | TPLF | Formal_FDI_Mixed | 0.137164596 | 0.0581741283 | 0.103648978 | 0.00324151934 | 0 |
| B | TPF | SlowDrift_Combined | 0.45057349 | 0.16823399 | 0.237902346 | 0.00517052712 | 172 |
| B | TPF | Formal_FDI_Mixed | 0.198509555 | 0.193116173 | 0.208374435 | 0.00624572036 | 243 |
| B | TPLF | SlowDrift_Combined | 0.29101398 | 0.0900768471 | 0.147968482 | 0.00286360781 | 45 |
| B | TPLF | Formal_FDI_Mixed | 0.0766257047 | 0.0363666867 | 0.0609629581 | 0.00126110022 | 64 |
| C | TPF | SlowDrift_Combined | 0.201350539 | 0.142297827 | 0.144124638 | 0.00146952951 | 0 |
| C | TPF | Formal_FDI_Mixed | 0.178690193 | 0.139387971 | 0.14984314 | 0.00136541679 | 0 |
| C | TPLF | SlowDrift_Combined | 0.0766286714 | 0.0297061823 | 0.0413068606 | 0.000277788185 | 0 |
| C | TPLF | Formal_FDI_Mixed | 0.0231965034 | 0.0206581428 | 0.0285753397 | 0.000186026649 | 0 |
| D | TPF | SlowDrift_Combined | 0.192563006 | 0.137970921 | 0.139282805 | 0.00133743795 | 150 |
| D | TPF | Formal_FDI_Mixed | 0.174949995 | 0.136195533 | 0.145894979 | 0.00130535164 | 166 |
| D | TPLF | SlowDrift_Combined | 0.0710664136 | 0.0283040357 | 0.0390080581 | 0.000250915411 | 24 |
| D | TPLF | Formal_FDI_Mixed | 0.0223133908 | 0.0204742766 | 0.0281711087 | 0.000180872287 | 29 |

## Table III. Stress timing and loss

| Variant | TimingSource | VehStep_P95_ms | MinSpacing_m | GradEdgeValidRate | CommonTaskLoss_Fix20 |
| --- | --- | --- | --- | --- | --- |
| strict_archive | archived_reference | 2583.7209 | 14.150178 | 0.743093093 | 0.173725344 |
| analytical | new_parallel_run | 1652.1197 | 14.150178 | 0.743093093 | 0.173725344 |
| analytical_warm_early | new_parallel_run | 502.842 | 13.2419066 | 0.688438438 | 0.20640641 |
| analytical_warm_early_reset | new_parallel_run | 650.21 | 13.3396084 | 0.811711712 | 0.212105209 |

## Table IV. Supplementary sensitivity and safety

| Category | Condition | Metric | Value | Denominator | Unit |
| --- | --- | --- | --- | --- | --- |
| Dead zone | TPF_RunningOnly_Update | tau_q | 0.001 | NA | 1 |
| Dead zone | TPF_RunningOnly_Update | Updated windows | 0 | NA | windows |
| Dead zone | TPF_RunningOnly_Update | Peak realized authorization drift | 0 | NA | 1 |
| Dead zone | TPF_DualChannel_NoTermGrad | tau_q | 0.001 | NA | 1 |
| Dead zone | TPF_DualChannel_NoTermGrad | Updated windows | 0 | NA | windows |
| Dead zone | TPF_DualChannel_NoTermGrad | Peak realized authorization drift | 0 | NA | 1 |
| Dead zone | TPF_DualChannel_Update | tau_q | 0.001 | NA | 1 |
| Dead zone | TPF_DualChannel_Update | Updated windows | 60 | NA | windows |
| Dead zone | TPF_DualChannel_Update | Peak realized authorization drift | 0.170579871 | NA | 1 |
| Dead zone | TPLF_RunningOnly_Update | tau_q | 0.001 | NA | 1 |
| Dead zone | TPLF_RunningOnly_Update | Updated windows | 0 | NA | windows |
| Dead zone | TPLF_RunningOnly_Update | Peak realized authorization drift | 0 | NA | 1 |
| Dead zone | TPLF_DualChannel_NoTermGrad | tau_q | 0.001 | NA | 1 |
| Dead zone | TPLF_DualChannel_NoTermGrad | Updated windows | 0 | NA | windows |
| Dead zone | TPLF_DualChannel_NoTermGrad | Peak realized authorization drift | 0 | NA | 1 |
| Dead zone | TPLF_DualChannel_Update | tau_q | 0.001 | NA | 1 |
| Dead zone | TPLF_DualChannel_Update | Updated windows | 19 | NA | windows |
| Dead zone | TPLF_DualChannel_Update | Peak realized authorization drift | 0.057879057 | NA | 1 |
| Dead zone | TPF_RunningOnly_Update_tauQ_1e-05 | tau_q | 1e-05 | NA | 1 |
| Dead zone | TPF_RunningOnly_Update_tauQ_1e-05 | Updated windows | 0 | NA | windows |
| Dead zone | TPF_RunningOnly_Update_tauQ_1e-05 | Peak realized authorization drift | 0 | NA | 1 |
| Dead zone | TPF_DualChannel_NoTermGrad_tauQ_1e-05 | tau_q | 1e-05 | NA | 1 |
| Dead zone | TPF_DualChannel_NoTermGrad_tauQ_1e-05 | Updated windows | 0 | NA | windows |
| Dead zone | TPF_DualChannel_NoTermGrad_tauQ_1e-05 | Peak realized authorization drift | 0 | NA | 1 |
| Dead zone | TPF_DualChannel_Update_tauQ_1e-05 | tau_q | 1e-05 | NA | 1 |
| Dead zone | TPF_DualChannel_Update_tauQ_1e-05 | Updated windows | 152 | NA | windows |
| Dead zone | TPF_DualChannel_Update_tauQ_1e-05 | Peak realized authorization drift | 0.170807435 | NA | 1 |
| Dead zone | TPLF_RunningOnly_Update_tauQ_1e-05 | tau_q | 1e-05 | NA | 1 |
| Dead zone | TPLF_RunningOnly_Update_tauQ_1e-05 | Updated windows | 0 | NA | windows |
| Dead zone | TPLF_RunningOnly_Update_tauQ_1e-05 | Peak realized authorization drift | 0 | NA | 1 |
| Dead zone | TPLF_DualChannel_NoTermGrad_tauQ_1e-05 | tau_q | 1e-05 | NA | 1 |
| Dead zone | TPLF_DualChannel_NoTermGrad_tauQ_1e-05 | Updated windows | 0 | NA | windows |
| Dead zone | TPLF_DualChannel_NoTermGrad_tauQ_1e-05 | Peak realized authorization drift | 0 | NA | 1 |
| Dead zone | TPLF_DualChannel_Update_tauQ_1e-05 | tau_q | 1e-05 | NA | 1 |
| Dead zone | TPLF_DualChannel_Update_tauQ_1e-05 | Updated windows | 82 | NA | windows |
| Dead zone | TPLF_DualChannel_Update_tauQ_1e-05 | Peak realized authorization drift | 0.080924977 | NA | 1 |
| Dead zone | TPF_RunningOnly_Update_tauQ_0 | tau_q | 0 | NA | 1 |
| Dead zone | TPF_RunningOnly_Update_tauQ_0 | Updated windows | 172 | NA | windows |
| Dead zone | TPF_RunningOnly_Update_tauQ_0 | Peak realized authorization drift | 1.61980612e-06 | NA | 1 |
| Dead zone | TPF_DualChannel_NoTermGrad_tauQ_0 | tau_q | 0 | NA | 1 |
| Dead zone | TPF_DualChannel_NoTermGrad_tauQ_0 | Updated windows | 211 | NA | windows |
| Dead zone | TPF_DualChannel_NoTermGrad_tauQ_0 | Peak realized authorization drift | 1.59445727e-06 | NA | 1 |
| Dead zone | TPF_DualChannel_Update_tauQ_0 | tau_q | 0 | NA | 1 |
| Dead zone | TPF_DualChannel_Update_tauQ_0 | Updated windows | 237 | NA | windows |
| Dead zone | TPF_DualChannel_Update_tauQ_0 | Peak realized authorization drift | 0.170816438 | NA | 1 |
| Dead zone | TPLF_RunningOnly_Update_tauQ_0 | tau_q | 0 | NA | 1 |
| Dead zone | TPLF_RunningOnly_Update_tauQ_0 | Updated windows | 164 | NA | windows |
| Dead zone | TPLF_RunningOnly_Update_tauQ_0 | Peak realized authorization drift | 4.62556737e-07 | NA | 1 |
| Dead zone | TPLF_DualChannel_NoTermGrad_tauQ_0 | tau_q | 0 | NA | 1 |
| Dead zone | TPLF_DualChannel_NoTermGrad_tauQ_0 | Updated windows | 172 | NA | windows |
| Dead zone | TPLF_DualChannel_NoTermGrad_tauQ_0 | Peak realized authorization drift | 1.84029183e-07 | NA | 1 |
| Dead zone | TPLF_DualChannel_Update_tauQ_0 | tau_q | 0 | NA | 1 |
| Dead zone | TPLF_DualChannel_Update_tauQ_0 | Updated windows | 235 | NA | windows |
| Dead zone | TPLF_DualChannel_Update_tauQ_0 | Peak realized authorization drift | 0.081195811 | NA | 1 |
| Parameter sensitivity | c0_1 | Ed_RMS | 0.0985947196 | NA |  |
| Parameter sensitivity | c0_1 | Ev_RMS | 0.202966901 | NA |  |
| Parameter sensitivity | c0_1 | DeltaU_RMS | 146.251903 | NA |  |
| Parameter sensitivity | c0_1 | CommonTaskLoss_Fix20 | 0.00243937862 | NA |  |
| Parameter sensitivity | c0_1 | MeanTaskLoss | 0.00243937862 | NA |  |
| Parameter sensitivity | ds_5 | Ed_RMS | 0.147985522 | NA |  |
| Parameter sensitivity | ds_5 | Ev_RMS | 0.793779031 | NA |  |
| Parameter sensitivity | ds_5 | DeltaU_RMS | 71.7198042 | NA |  |
| Parameter sensitivity | ds_5 | CommonTaskLoss_Fix20 | 0.00131289569 | NA |  |
| Parameter sensitivity | ds_5 | MeanTaskLoss | 0.00213413499 | NA |  |
| Five-step envelope | TPF brake | V0 envelope violations | 0 | 176 | windows |
| Five-step envelope | TPF brake | Predecessor envelope violations | 0 | 3334 | windows |
| Radar cache | TPF brake | Configured retention cache | 5 | NA | steps |
| Radar cache | TPF brake | Maximum finite cache age | 5 | 3600 | steps |
| Radar cache | TPF brake | No lead observation | 10 | 3600 | vehicle steps |
| Counterfactual Eq. 29 | TPF 3<-2 | Edge revocation value | 0.00233177516 | NA | 1 |
| Counterfactual Eq. 29 | TPF 3<-1 | Edge revocation value | 0.00260281962 | NA | 1 |
| Counterfactual Eq. 29 | TPLF 3<-2 | Edge revocation value | 0.000828986613 | NA | 1 |
| Counterfactual Eq. 29 | TPLF 3<-1 | Edge revocation value | 0.000441037585 | NA | 1 |

