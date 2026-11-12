## Requests (prompt: What is 17 × 23? Answer with the number only.)

| model | setting | try | status | finish | reasoning tokens | completion tokens | reasoning_content chars | <think> in content | answer (end) | s | cost | underlying model |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| XiaomiMiMo/MiMo-V2.6-Pro-RL | default | 0 | ok | stop | 11 | 17 | 13 | no | 391 | 0.5 | $0.0000 | hosted_vllm/XiaomiMiMo/MiMo-V2.6-Pro-RL |
| XiaomiMiMo/MiMo-V2.6-Pro-RL | default | 1 | ok | stop | 11 | 17 | 13 | no | 391 | 0.5 | $0.0000 | hosted_vllm/XiaomiMiMo/MiMo-V2.6-Pro-RL |
| XiaomiMiMo/MiMo-V2.6-Pro-RL | none | 0 | ok | stop | 0 | 4 | 0 | no | 391 | 0.2 | $0.0000 | hosted_vllm/XiaomiMiMo/MiMo-V2.6-Pro-RL |
| XiaomiMiMo/MiMo-V2.6-Pro-RL | none | 1 | ok | stop | 0 | 4 | 0 | no | 391 | 0.2 | $0.0000 | hosted_vllm/XiaomiMiMo/MiMo-V2.6-Pro-RL |
| XiaomiMiMo/MiMo-V2.6-Pro-RL | low | 0 | ok | stop | 35 | 41 | 43 | no | 391 | 1.9 | $0.0000 | hosted_vllm/XiaomiMiMo/MiMo-V2.6-Pro-RL |
| XiaomiMiMo/MiMo-V2.6-Pro-RL | low | 1 | ok | stop | 11 | 17 | 13 | no | 391 | 0.6 | $0.0000 | hosted_vllm/XiaomiMiMo/MiMo-V2.6-Pro-RL |
| XiaomiMiMo/MiMo-V2.6-Pro-RL | medium | 0 | ok | stop | 11 | 17 | 13 | no | 391 | 0.6 | $0.0000 | hosted_vllm/XiaomiMiMo/MiMo-V2.6-Pro-RL |
| XiaomiMiMo/MiMo-V2.6-Pro-RL | medium | 1 | ok | stop | 11 | 17 | 13 | no | 391 | 0.6 | $0.0000 | hosted_vllm/XiaomiMiMo/MiMo-V2.6-Pro-RL |
| XiaomiMiMo/MiMo-V2.6-Pro-RL | high | 0 | ok | stop | 11 | 17 | 13 | no | 391 | 0.5 | $0.0000 | hosted_vllm/XiaomiMiMo/MiMo-V2.6-Pro-RL |
| XiaomiMiMo/MiMo-V2.6-Pro-RL | high | 1 | ok | stop | 11 | 17 | 13 | no | 391 | 0.5 | $0.0000 | hosted_vllm/XiaomiMiMo/MiMo-V2.6-Pro-RL |

## Per model and setting

| model | setting | answered | reasoning tokens | completion tokens | reasoning_content chars | answers with <think> | slowest s | cost per request |
|---|---|---|---|---|---|---|---|---|
| XiaomiMiMo/MiMo-V2.6-Pro-RL | default | 2/2 | 11 | 17 | 13 | 0 | 0.5 | $0.0000 |
| XiaomiMiMo/MiMo-V2.6-Pro-RL | none | 2/2 | 0 | 4 | 0 | 0 | 0.2 | $0.0000 |
| XiaomiMiMo/MiMo-V2.6-Pro-RL | low | 2/2 | 23 | 29 | 28 | 0 | 1.9 | $0.0000 |
| XiaomiMiMo/MiMo-V2.6-Pro-RL | medium | 2/2 | 11 | 17 | 13 | 0 | 0.6 | $0.0000 |
| XiaomiMiMo/MiMo-V2.6-Pro-RL | high | 2/2 | 11 | 17 | 13 | 0 | 0.5 | $0.0000 |

Total cost: $0.0001 (log: /home/elena.aschmann/llm-asm-newmodels/results/probe_reasoning.jsonl)
