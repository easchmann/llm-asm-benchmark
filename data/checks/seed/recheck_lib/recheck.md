## Passing answers rechecked with poisoned caller-saved registers

control: the drivers rebuilt with the unchanged headers; poisoned: ymm8-15, bits 64-255 of ymm0-7, rax, r10 and r11 filled with a NaN pattern before the call.

| model (run) | passing answers | pass again (control) | fail when poisoned | share |
|---|---|---|---|---|
| MiMo-V2.6-Pro-RL (desc_lib) | 80 | 80 | 0 | 0.0% |
| Kimi-K3.1-Pro (desc_lib) | 80 | 80 | 0 | 0.0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | 16 | 16 | 0 | 0.0% |

## Answers that fail when poisoned

| run | cell | stage | first failure |
|---|---|---|---|

