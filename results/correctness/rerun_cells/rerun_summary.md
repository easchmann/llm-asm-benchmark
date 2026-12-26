# Cells with more than one attempt in the frozen records

| run | cells with 2+ attempts | time rule and file order keep different attempts | first answer failed, kept round 0 passes (up) | first answer passed, kept round 0 fails (down) |
|---|---|---|---|---|
| desc_full | 25 | 0 | 5 | 0 |
| desc_claude | 1 | 0 | 1 | 0 |
| desc_viac | 37 | 0 | 0 | 0 |
| desc_thinking | 110 | 0 | 1 | 0 |
| desc_spark | 188 | 7 | 0 | 0 |
| desc_lib | 198 | 0 | 1 | 0 |
| desc_plan | 76 | 0 | 2 | 0 |
| desc_refplan | 71 | 0 | 0 | 0 |

Total up: 10, down: 0.

## Cells up (first answer failed, rerun passed on its first try)

- desc_full atax__L0__XiaomiMiMo_MiMo-V2.6-Pro-RL__rep0
- desc_full atax__L2__moonshotai_Kimi-K3__rep2
- desc_full nrm2__L2__moonshotai_Kimi-K3__rep4
- desc_full nrm2__L3__moonshotai_Kimi-K3__rep4
- desc_full spmv__L2__moonshotai_Kimi-K3__rep0
- desc_claude syrk__L1__claude-opus-5@thinking-off__rep2
- desc_thinking sort8__L0__zai-org_GLM-5.3-Flash@reasoning-none__rep0
- desc_lib cg__L3__zai-org_GLM-5.3-Flash__rep0
- desc_plan lower_bound__L0__zai-org_GLM-5.3-Flash__rep0
- desc_plan spmv__L1__moonshotai_Kimi-K3__rep4

## Cells down


## First-try rate (% of requested-and-attempted cells with a complete attempt): kept attempt vs. first answered attempt

| run | variant | kernel set | cells | kept | first answer | diff (points) |
|---|---|---|---|---|---|---|
| desc_claude | claude-opus-5@thinking-off | textbook | 480 | 83.1 | 82.9 | -0.2 |
| desc_full | XiaomiMiMo/MiMo-V2.6-Pro-RL | textbook | 480 | 65.8 | 65.6 | -0.2 |
| desc_full | moonshotai/Kimi-K3 | textbook | 480 | 87.1 | 86.2 | -0.8 |
| desc_lib | zai-org/GLM-5.3-Flash | library | 80 | 26.2 | 25.0 | -1.2 |
| desc_plan | moonshotai/Kimi-K3 | textbook | 480 | 89.8 | 89.6 | -0.2 |
| desc_plan | zai-org/GLM-5.3-Flash | textbook | 480 | 28.1 | 27.9 | -0.2 |
| desc_thinking | zai-org/GLM-5.3-Flash@reasoning-none | textbook | 480 | 64.6 | 64.4 | -0.2 |
