# Failure-category numbers quoted in the text

Labels: results/error_analysis/{,new/,claude/}failures.csv. Shares in %, half-up rounding.

## Open-weight models, no plan: 4311 failed attempts
A 1512 (35%), B 268 (6%), C 608 (14%), D 1172 (27%), E 302 (7%), F 415 (10%), X 34 (1%)
- A+C+D pooled: 76 [71, 81] (kernel bootstrap, 2000 resamples, seed 0, percentile)
- F pooled: 10 [8, 12] (kernel bootstrap, 2000 resamples, seed 0, percentile)
- A+C+D, models weighted equally: 65 [58, 71] (kernel bootstrap, 2000 resamples, seed 0, percentile)
- F, models weighted equally: 16 [10, 23] (kernel bootstrap, 2000 resamples, seed 0, percentile)

## Per model, no plan (share of the model's failed attempts)

- Qwen3.8-27B (1479): A 53%, B 4%, C 16%, D 19%, E 1%, F 6%, X 1%; first-try share of C 12%
- DeepSeek-V4-Flash (1092): A 23%, B 16%, C 20%, D 25%, E 5%, F 11%, X 0%; first-try share of C 14%
- GLM-5.3-Flash (597): A 20%, B 2%, C 12%, D 31%, E 14%, F 21%, X 1%; first-try share of C 10%
- Kimi-K3 (70): A 29%, B 1%, C 6%, D 13%, E 40%, F 11%; first-try share of C 6%
- Kimi-K3.1-Pro (8): A 25%, D 13%, E 13%, F 38%, X 13%; first-try share of C 0%
- Nemotron-3-Ultra (869): A 32%, B 2%, C 6%, D 43%, E 12%, F 4%, X 1%; first-try share of C 5%
- MiMo-V2.6-Pro-RL (196): A 24%, B 1%, C 18%, D 25%, E 11%, F 20%, X 1%; first-try share of C 19%

## Claude variants: 1616 failed attempts, C 570 (35%)

- Claude Haiku~4.5, no thinking: D 179, of these flags_condition 104; first-try share of C 24%; C per cell 2.9
- Claude Haiku~4.5, thinking: D 99, of these flags_condition 72; first-try share of C 19%; C per cell 0.8
- Claude Sonnet~5, no thinking: D 31, of these flags_condition 1; first-try share of C 49%; C per cell 1.2
- Claude Opus~5, no thinking: D 15, of these flags_condition 0; first-try share of C 60%; C per cell 0.6
- Claude Sonnet~5, thinking: D 5, of these flags_condition 4; first-try share of C 56%; C per cell 0.3
- Claude Sonnet~5.5, thinking: D 0, of these flags_condition 0; first-try share of C 0%; C per cell 0.0
- Claude Haiku~5.5, thinking: D 2, of these flags_condition 1; first-try share of C 44%; C per cell 0.1
- Claude Opus~5.5, thinking: D 0, of these flags_condition 0; first-try share of C 38%; C per cell 0.0
- Claude Opus~5, thinking: D 0, of these flags_condition 0; first-try share of C 29%; C per cell 0.0
- Nemotron-3-Ultra: D 373, of these flags_condition 132

## Judge verdicts

- open-weight: 4955 of 12840 failed attempts; Claude: 615 of 1616
- four models judged first: 3718 verdicts, D 60%
- all 5570 verdicts: D 64%

## Plan: assembler errors without Qwen3.8-27B

- desc_full: A share 35%, without Qwen 25%; A per 100 cells: Qwen 164.8, others 25.0
- desc_refplan: A share 53%, without Qwen 34%; A per 100 cells: Qwen 290.6, others 20.5

## Repair transitions, open-weight models, no plan (attempt k -> k+1)

| from | n | pass in next round | same category |
|---|---|---|---|
| A | 1354 | 19% | 44% |
| B | 251 | 11% | 41% |
| C | 449 | 27% | 43% |
| D | 837 | 29% | 46% |
| E | 243 | 56% | 27% |
| F | 332 | 47% | 24% |
| X | 30 | 10% | 7% |
