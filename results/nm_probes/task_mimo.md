## Requests (prompt: spark_faceflux L0)

| model | setting | try | status | finish | reasoning tokens | completion tokens | reasoning_content chars | <think> in content | answer (end) | s | cost | underlying model |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| XiaomiMiMo/MiMo-V2.6-Pro-RL | default | 0 | HTTP 504: Gateway Time-out | - | None | None | - | no | - | 600.1 | $0.0000 | - |
| XiaomiMiMo/MiMo-V2.6-Pro-RL | none | 0 | ok | stop | 0 | 18498 | 0 | no | ce it as one final code block. | 266.2 | $0.0092 | hosted_vllm/XiaomiMiMo/MiMo-V2.6-Pro-RL |

## Per model and setting

| model | setting | answered | reasoning tokens | completion tokens | reasoning_content chars | answers with <think> | slowest s | cost per request |
|---|---|---|---|---|---|---|---|---|
| XiaomiMiMo/MiMo-V2.6-Pro-RL | default | 0/1 | - | - | - | 0 | 600.1 | $0.0000 |
| XiaomiMiMo/MiMo-V2.6-Pro-RL | none | 1/1 | 0 | 18498 | 0 | 0 | 266.2 | $0.0092 |

Total cost: $0.0092 (log: /home/elena.aschmann/llm-asm-newmodels/results/probe_reasoning.jsonl)
