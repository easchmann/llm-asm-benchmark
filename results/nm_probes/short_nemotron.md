## Requests (prompt: What is 17 × 23? Answer with the number only.)

| model | setting | try | status | finish | reasoning tokens | completion tokens | reasoning_content chars | <think> in content | answer (end) | s | cost | underlying model |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | default | 0 | ok | stop | 21 | 26 | 71 | no | 391 | 2.2 | $0.0000 | hosted_vllm/nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | default | 1 | ok | stop | 87 | 92 | 196 | no | 391 | 0.9 | $0.0001 | hosted_vllm/nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | none | 0 | ok | stop | 0 | 4 | 0 | no | 391 | 0.3 | $0.0000 | hosted_vllm/nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | none | 1 | ok | stop | 0 | 4 | 0 | no | 391 | 0.3 | $0.0000 | hosted_vllm/nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | low | 0 | ok | stop | 25 | 30 | 89 | no | 391 | 0.7 | $0.0000 | hosted_vllm/nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | low | 1 | ok | stop | 53 | 58 | 100 | no | 391 | 1.1 | $0.0001 | hosted_vllm/nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | medium | 0 | ok | stop | 93 | 98 | 195 | no | 391 | 1.2 | $0.0001 | hosted_vllm/nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | medium | 1 | ok | stop | 82 | 87 | 145 | no | 391 | 0.5 | $0.0001 | hosted_vllm/nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | high | 0 | ok | stop | 76 | 81 | 163 | no | 391 | 0.4 | $0.0001 | hosted_vllm/nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | high | 1 | ok | stop | 22 | 27 | 81 | no | 391 | 0.2 | $0.0000 | hosted_vllm/nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B |

## Per model and setting

| model | setting | answered | reasoning tokens | completion tokens | reasoning_content chars | answers with <think> | slowest s | cost per request |
|---|---|---|---|---|---|---|---|---|
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | default | 2/2 | 54 | 59 | 134 | 0 | 2.2 | $0.0001 |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | none | 2/2 | 0 | 4 | 0 | 0 | 0.3 | $0.0000 |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | low | 2/2 | 39 | 44 | 94 | 0 | 1.1 | $0.0000 |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | medium | 2/2 | 88 | 92 | 170 | 0 | 1.2 | $0.0001 |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | high | 2/2 | 49 | 54 | 122 | 0 | 0.4 | $0.0001 |

Total cost: $0.0005 (log: /home/elena.aschmann/llm-asm-newmodels/results/probe_reasoning.jsonl)
