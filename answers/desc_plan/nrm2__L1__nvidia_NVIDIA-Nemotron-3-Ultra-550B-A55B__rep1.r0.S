/* double nrm2(long n, const double *x)
 * Computes the Euclidean norm (2-norm) of a double-precision vector x of length n.
 * Returns sqrt(sum_{i=0}^{n-1} x[i] * x[i]).
 * Uses AVX2 for vectorized computation, SSE2 for scalar tail.
 * System V AMD64 ABI: n in RDI, x in RSI, result in XMM0.
 */
.section .text
.align 16
.globl nrm2
.type nrm2, @function

nrm2:
    /* Registers:
     * RDI: n (input)
     * RSI: pointer to x (input)
     * RAX: main loop counter (n/16)
     * RCX: remainder loop counters
     * YMM0-YMM3: vector accumulators (4 x 4 doubles = 16 elements per iteration)
     * YMM4-YMM7: temporary vector registers for loads
     * XMM0: final result (low 64 bits)
     */

    /* Initialize accumulators to zero */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* Main loop: process 16 elements per iteration (4 YMM loads) */
    mov     %rdi, %rax
    shr     $4, %rax                 /* rax = n / 16 */
    test    %rax, %rax
    jz      .Lremainder_4

.Lmain_loop:
    /* Load 4 YMM vectors (16 doubles) */
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    /* Square each element */
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    /* Accumulate */
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    /* Advance pointer by 128 bytes (16 doubles) */
    add     $128, %rsi

    dec     %rax
    jnz     .Lmain_loop

.Lremainder_4:
    /* Process remaining full YMM chunks (4 elements each) */
    mov     %rdi, %rcx
    and     $15, %rcx                /* rcx = n % 16 */
    shr     $2, %rcx                 /* rcx = (n % 16) / 4 */
    test    %rcx, %rcx
    jz      .Lremainder_1

.Lloop_4:
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $32, %rsi                /* 4 doubles = 32 bytes */
    dec     %rcx
    jnz     .Lloop_4

.Lremainder_1:
    /* Process last 0-3 elements with scalar SSE2 */
    mov     %rdi, %rcx
    and     $3, %rcx                 /* rcx = n % 4 */
    test    %rcx, %rcx
    jz      .Lreduce

.Lloop_1:
    movsd   (%rsi), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm0             /* accumulate into low lane of xmm0 (part of ymm0) */
    add     $8, %rsi
    dec     %rcx
    jnz     .Lloop_1

.Lreduce:
    /* Horizontal reduction of the four YMM accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0      /* ymm0 += ymm1 */
    vaddpd  %ymm3, %ymm2, %ymm2      /* ymm2 += ymm3 */
    vaddpd  %ymm2, %ymm0, %ymm0      /* ymm0 += ymm2 */

    /* Now ymm0 contains 4 partial sums. Reduce to scalar. */
    vextractf128 $1, %ymm0, %xmm1    /* high 128 bits -> xmm1 */
    vaddpd  %xmm1, %xmm0, %xmm0      /* xmm0 += xmm1 (now 2 doubles) */
    vhaddpd %xmm0, %xmm0, %xmm0      /* horizontal add: xmm0[63:0] = sum of both doubles */
    vsqrtsd %xmm0, %xmm0, %xmm0      /* square root of low double */

    ret

.size nrm2, .-nrm2
