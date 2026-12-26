#include <x86intrin.h>

.text
.global nrm2
.type nrm2, @function

nrm2:
    /* Arguments:
       RDI = n (long)
       RSI = x (const double *)
       Return: XMM0 = double
    */

    testq %rdi, %rdi
    jle .Lreturn_zero

    /* Use AVX2 (YMM registers) for 4 doubles per vector. */
    vxorpd %ymm0, %ymm0, %ymm0        # accumulator 0
    vxorpd %ymm1, %ymm1, %ymm1        # accumulator 1
    vxorpd %ymm2, %ymm2, %ymm2        # accumulator 2
    vxorpd %ymm3, %ymm3, %ymm3        # accumulator 3

    movq %rdi, %rcx                   # n
    shrq $4, %rcx                     # number of 16-element chunks (4 YMM * 4 doubles)
    jz .Lcleanup_avx2

    /* Main loop: process 16 doubles per iteration (4 YMM registers) */
.Lloop_avx2:
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    vmulpd %ymm4, %ymm4, %ymm4
    vmulpd %ymm5, %ymm5, %ymm5
    vmulpd %ymm6, %ymm6, %ymm6
    vmulpd %ymm7, %ymm7, %ymm7

    vaddpd %ymm4, %ymm0, %ymm0
    vaddpd %ymm5, %ymm1, %ymm1
    vaddpd %ymm6, %ymm2, %ymm2
    vaddpd %ymm7, %ymm3, %ymm3

    addq $128, %rsi                   # 16 doubles * 8 bytes = 128 bytes
    decq %rcx
    jnz .Lloop_avx2

    /* Combine the four accumulators */
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0

    /* Horizontal sum of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /* Now handle remaining elements (n % 16) */
.Lcleanup_avx2:
    andq $15, %rdi
    jz .Lsqrt

    /* Use SSE2 for the remainder (1-15 elements) */
    vxorpd %xmm1, %xmm1, %xmm1
.Lcleanup_loop:
    vmovsd (%rsi), %xmm2
    vmulsd %xmm2, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    addq $8, %rsi
    decq %rdi
    jnz .Lcleanup_loop

    vaddsd %xmm1, %xmm0, %xmm0

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.Lreturn_zero:
    vxorpd %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
