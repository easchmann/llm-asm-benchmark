## Requests (prompt: spark_faceflux L0)

| model | setting | try | status | finish | reasoning tokens | completion tokens | reasoning_content chars | <think> in content | answer (end) | s | cost | underlying model |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | default | 0 | ok | stop | 19126 | 21850 | 51506 | no | 12 popq %rbx popq %rbp ret ``` | 216.9 | $0.0196 | hosted_vllm/nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | none | 0 | ok | stop | 0 | 17692 | 0 | no | faceflux, .-spark_faceflux ``` | 87.7 | $0.0159 | hosted_vllm/nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B |

## Per model and setting

| model | setting | answered | reasoning tokens | completion tokens | reasoning_content chars | answers with <think> | slowest s | cost per request |
|---|---|---|---|---|---|---|---|---|
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | default | 1/1 | 19126 | 21850 | 51506 | 0 | 216.9 | $0.0196 |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | none | 1/1 | 0 | 17692 | 0 | 0 | 87.7 | $0.0159 |

Total cost: $0.0355 (log: /home/elena.aschmann/llm-asm-newmodels/results/probe_reasoning.jsonl)
## Requests (prompt: gemm L3)

| model | setting | try | status | finish | reasoning tokens | completion tokens | reasoning_content chars | <think> in content | answer (end) | s | cost | underlying model |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | default | 0 | ok | stop | 8297 | 10122 | 24642 | no | rbx ret .size gemm, .-gemm ``` | 28.6 | $0.0090 | hosted_vllm/nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | none | 0 | ok | stop | 0 | 1667 | 0 | no | rbp ret .size gemm, .-gemm ``` | 5.9 | $0.0015 | hosted_vllm/nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B |

## Per model and setting

| model | setting | answered | reasoning tokens | completion tokens | reasoning_content chars | answers with <think> | slowest s | cost per request |
|---|---|---|---|---|---|---|---|---|
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | default | 1/1 | 8297 | 10122 | 24642 | 0 | 28.6 | $0.0090 |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | none | 1/1 | 0 | 1667 | 0 | 0 | 5.9 | $0.0015 |

Total cost: $0.0105 (log: /home/elena.aschmann/llm-asm-newmodels/results/probe_reasoning.jsonl)
