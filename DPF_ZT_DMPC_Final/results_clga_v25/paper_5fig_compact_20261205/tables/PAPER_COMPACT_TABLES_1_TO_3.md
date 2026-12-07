# CLGA-ZT-DMPC compact paper tables

## Table I. 15-vehicle benchmarks and core ablations

| Topology | Method | Ed RMS (m) | Ev RMS (m/s) | Input RMS (N m) | Jfix20 (x10^-3) | Upd. windows | Peak abs. q |
| --- | --- | --- | --- | --- | --- | --- | --- |
| TPF | Original DMPC | 0.218952 | 0.473631 | 432.026 | 20.9096 | -- | -- |
| TPF | Zhang et al. | 0.185479 | 0.265165 | 672.024 | 49.9227 | -- | -- |
| TPF | DPF-ZT | 0.0391517 | 0.115882 | 118.117 | 1.48382 | -- | -- |
| TPF | Fallback-Only | 1.16273 | 1.00881 | 12.3434 | 4.95023 | 0 | -- |
| TPF | M0: Fixed | 0.11008 | 0.523588 | 54.6113 | 0.793833 | 0 | 0.0634605 |
| TPF | M1: Running-only | 0.0389917 | 0.115144 | 119.3 | 1.5113 | 0 | 1.27397e-07 |
| TPF | M2: No term. grad. | 0.11008 | 0.523588 | 54.6113 | 0.793833 | 0 | 1.09359e-07 |
| TPF | No-dir.-grad. | 0.0697276 | 0.370425 | 80.0259 | 0.868055 | 182 | -- |
| TPF | M3: CLGA-ZT-DMPC | 0.109133 | 0.521583 | 52.2258 | 0.756087 | 60 | 0.0571573 |
| TPLF | Original DMPC | 0.134244 | 0.181101 | 248.2 | 7.10911 | -- | -- |
| TPLF | Zhang et al. | 0.185479 | 0.265165 | 672.024 | 49.9227 | -- | -- |
| TPLF | DPF-ZT | 0.0247166 | 0.0872026 | 61.7284 | 0.428459 | -- | -- |
| TPLF | Fallback-Only | 0.223206 | 0.200839 | 23.2853 | 0.256613 | 0 | -- |
| TPLF | M0: Fixed | 0.0230779 | 0.112264 | 39.3209 | 0.194756 | 0 | 0.00687154 |
| TPLF | M1: Running-only | 0.0247171 | 0.0872029 | 61.7151 | 0.428293 | 0 | 3.40898e-08 |
| TPLF | M2: No term. grad. | 0.0230779 | 0.112264 | 39.3209 | 0.194756 | 0 | 1.67026e-08 |
| TPLF | No-dir.-grad. | 0.027088 | 0.102465 | 49.9788 | 0.300914 | 126 | -- |
| TPLF | M3: CLGA-ZT-DMPC | 0.0227553 | 0.112219 | 38.727 | 0.189254 | 19 | 0.0064526 |

TPF M1 achieves spacing RMS 0.039 m. Its common loss and control variation are 2.00 and 2.28 times M3. M2 peak gradients 1.7e-08--1.1e-07 stay within the dead zone, so its zero updates reproduce M0.

## Table II. 20-vehicle attack schedule and factorial comparison

### A. Archive attack schedule

| Receiver | Sender | Attack | Start1_s | End1_s | Start2_s | End2_s |
| --- | --- | --- | --- | --- | --- | --- |
| 6 | 4 | slow drift | 2.5 | 5.5 | 17.5 | 20 |
| 10 | 9 | packet loss | 4.5 | 6 | 18.5 | 19.5 |
| 14 | 12 | slow drift | 6.5 | 9.5 | 20 | 22.5 |
| 18 | 17 | Mixed FDI | 8.5 | 10.5 | 20.5 | 22 |

### B. Factorial comparison

| Group | Topology | Scenario | Attacked RMS (m) | Healthy RMS (m) | Local speed RMS (m/s) | Jfix20 (x10^-3) | Updated edges |
| --- | --- | --- | --- | --- | --- | --- | --- |
| A | TPF | Slow drift | 0.375413 | 0.130202 | 0.185998 | 3.12812 | 0 |
| A | TPF | Mixed FDI | 0.250533 | 0.204993 | 0.249012 | 9.34474 | 0 |
| A | TPLF | Slow drift | 0.225611 | 0.0690404 | 0.109362 | 1.68026 | 0 |
| A | TPLF | Mixed FDI | 0.137165 | 0.0581741 | 0.103649 | 3.24152 | 0 |
| B | TPF | Slow drift | 0.330508 | 0.128962 | 0.178393 | 3.00029 | 179 |
| B | TPF | Mixed FDI | 0.19851 | 0.193116 | 0.208374 | 6.24572 | 243 |
| B | TPLF | Slow drift | 0.215178 | 0.0665223 | 0.10832 | 1.7267 | 47 |
| B | TPLF | Mixed FDI | 0.0766257 | 0.0363667 | 0.060963 | 1.2611 | 64 |
| C | TPF | Slow drift | 0.157677 | 0.111722 | 0.113827 | 0.903532 | 0 |
| C | TPF | Mixed FDI | 0.17869 | 0.139388 | 0.149843 | 1.36542 | 0 |
| C | TPLF | Slow drift | 0.0593735 | 0.0230207 | 0.0320473 | 0.166821 | 0 |
| C | TPLF | Mixed FDI | 0.0231965 | 0.0206581 | 0.0285753 | 0.186027 | 0 |
| D | TPF | Slow drift | 0.150524 | 0.107626 | 0.109116 | 0.813254 | 147 |
| D | TPF | Mixed FDI | 0.17495 | 0.136196 | 0.145895 | 1.30535 | 166 |
| D | TPLF | Slow drift | 0.055096 | 0.0219401 | 0.0302732 | 0.150598 | 24 |
| D | TPLF | Mixed FDI | 0.0223134 | 0.0204743 | 0.0281711 | 0.180872 | 29 |
| Orig. | TPF | Slow drift | 0.585983 | 0.156228 | 0.256143 | 6.72286 | -- |
| Orig. | TPLF | Slow drift | 0.378978 | 0.126491 | 0.178384 | 3.07339 | -- |

A and B use packet admission; C and D share DPF admission. Fixed and gradient authorization start at 0.5. D reduces common loss in all four C/D cases. B reduces mixed-FDI loss by 33.2--61.1% relative to A. Under slow drift, Original DMPC minimum gaps (TPF/TPLF) are 16.256/17.516 m with 61/29 nonpositive solver exits.

## Table III. Numerical verification, safety and timing

### A. Terminal and safety checks

| Measure | Value | Reference | Unit |
| --- | --- | --- | --- |
| Terminal position residual | 0.999978 | 1 | tol |
| Terminal velocity residual | 0.495979 | 1 | tol |
| Terminal torque equilibrium residual | 0.0043839 | 1 | tol |
| S2 V3 certified | 6 | 6 | steps |
| S2 V3 interventions | 2 | 6 | steps |
| Degraded gap (c=0, h=0) | -45.9888 | -- | m |
| Degraded gap (c=0, auto-CTH) | 19.8029 | -- | m |
| V0 envelope violations | 0 | 176 | windows |
| Follower envelope violations | 0 | 3334 | windows |
| Maximum radar observation age | 5 | -- | steps |

### B. Module audit

| Module | S1 | S2 | Maximum |
| --- | --- | --- | --- |
| Dy* | 1.73585e-06 | 1.72458e-11 | 1.73585e-06 |
| DU* | 3.69209e-05 | 9.96265e-05 | 9.96265e-05 |
| Du^A | 3.35653e-05 | 3.33052e-05 | 3.35653e-05 |
| Sx | 2.60059e-05 | 3.6286e-05 | 3.6286e-05 |
| Sa | 1.92519e-06 | 5.21617e-06 | 5.21617e-06 |
| Dloss | 2.15286e-05 | 3.46148e-05 | 3.46148e-05 |

### B. Branch composition (percent)

| Condition | Interior | Analytical | StrictFD | ActiveSafety | Invalid | Valid |
| --- | --- | --- | --- | --- | --- | --- |
| TPF nominal | 100 | 0 | 0 | 0 | 0 | 100 |
| TPF drift | 100 | 0 | 0 | 0 | 0 | 100 |
| TPLF brake | 80.6306 | 0 | 6.17117 | 0 | 13.1982 | 86.8018 |
| TPF brake | 48.2132 | 0.42042 | 25.6757 | 0 | 25.6907 | 74.3093 |

### B. Authorization dead-zone sensitivity

| TauQ | Ablation windows | Full windows | Max. ablation drift | Cases |
| --- | --- | --- | --- | --- |
| 0.001 | 0 | 79 | 0 | 6 |
| 1e-05 | 0 | 234 | 0 | 6 |
| 0 | 719 | 472 | 1.61981e-06 | 6 |

### B. Branch-guarded FD checks

| Measure | Value | Reference | Unit |
| --- | --- | --- | --- |
| Matched gradient signs | 8 | 8 | edges |
| Branch-consistent differences | 23 | 24 | samples |
| Refined one-sided step | 7.8125e-05 | -- | 1 |
| Refined one-sided relative error | 6.30425e-05 | -- | 1 |

### C. Pressure-test timings

| Variant | TimingSource | P95 (ms) | Min. gap (m) | Valid fraction | Jfix20 (x10^-3) | Above 100 ms |
| --- | --- | --- | --- | --- | --- | --- |
| strict_archive | archived_reference | 2583.72 | 14.1502 | 0.743093 | 173.725 | Yes |
| analytical | new_parallel_run | 1652.12 | 14.1502 | 0.743093 | 173.725 | Yes |
| analytical_warm_early | new_parallel_run | 502.842 | 13.2419 | 0.688438 | 206.406 | Yes |
| analytical_warm_early_reset | new_parallel_run | 650.21 | 13.3396 | 0.811712 | 212.105 | Yes |

The branch-guarded refinement at 7.8125e-05 has relative error 6.304e-05. Archived pressure-test vehicle-step P95 spans 502.842--2583.721 ms, above the 100 ms sampling interval. TimingSource distinguishes the archived measurements; these timings do not establish a matched-environment speedup.

