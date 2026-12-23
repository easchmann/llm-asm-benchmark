/*
 * double dot(long n, const double *x, const double *y)
 *
 * x86-64 System V:  n -> %rdi, x -> %rsi, y -> %rdx, result in %xmm0
 *
 * Strategy: 8 independent vector accumulators (two 256-bit accs fold
 * their four lanes at the end) keeps the loop-carried dependency chain
 * far enough apart that the loop is limited only by load throughput.
 * Remaining elements (0..15) are handled by a 4-wide vector loop and a
 * scalar loop of at most 3 iterations.  Only AVX (a subset of AVX2
 * hardware) is used, no AVX-512, no calls.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4

dot:
        /* --- initialisation ------------------------------------------------ */
        vxorpd  %ymm4,  %ymm4,  %ymm4      /* accumulator 0 (x[i  ..i+3])     */
        vxorpd  %ymm5,  %ymm5,  %ymm5      /* accumulator 1 (x[i+4..i+7])     */
        vxorpd  %ymm6,  %ymm6,  %ymm6      /* accumulator 2 (x[i+8..i+11])    */
        vxorpd  %ymm7,  %ymm7,  %ymm7      /* accumulator 3 (x[i+12..i+15])   */
        vxorpd  %xmm15, %xmm15, %xmm15     /* scalar accumulator for the tail */

        movq    %rdi, %rcx                  /* rcx = number of elements left  */
        cmpq    $16, %rcx
        jb      .L_less16

        /* --- main loop: 16 doubles (8 vectors) per iteration ---------------- */
        .p2align 4
.L_loop16:
        vmovupd (%rsi),         %ymm0
        vmovupd (%rdx),         %ymm8
        vmulpd  %ymm8,  %ymm0,  %ymm0

        vmovupd 32(%rsi),       %ymm1
        vmovupd 32(%rdx),       %ymm9
        vmulpd  %ymm9,  %ymm1,  %ymm1
        vaddpd  %ymm0,  %ymm4,  %ymm4

        vmovupd 64(%rsi),       %ymm2
        vmovupd 64(%rdx),       %ymm10
        vmulpd  %ymm10, %ymm2,  %ymm2
        vaddpd  %ymm1,  %ymm5,  %ymm5

        vmovupd 96(%rsi),       %ymm3
        vmovupd 96(%rdx),       %ymm11
        vmulpd  %ymm11, %ymm3,  %ymm3
        vaddpd  %ymm2,  %ymm6,  %ymm6
        vaddpd  %ymm3,  %ymm7,  %ymm7

        addq    $128, %rsi
        addq    $128, %rdx
        subq    $16,  %rcx
        cmpq    $16,  %rcx
        jae     .L_loop16

        /* --- 4 doubles per iteration --------------------------------------- */
.L_less16:
        cmpq    $4, %rcx
        jb      .L_tail

        .p2align 4
.L_loop4:
        vmovupd (%rsi),         %ymm0
        vmovupd (%rdx),         %ymm1
        vmulpd  %ymm1,  %ymm0,  %ymm0
        vaddpd  %ymm0,  %ymm4,  %ymm4

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4,  %rcx
        cmpq    $4,  %rcx
        jae     .L_loop4

        /* --- at most 3 scalar elements ------------------------------------- */
.L_tail:
        testq   %rcx, %rcx
        jz      .L_reduce

.L_scalar:
        vmovsd  (%rsi),         %xmm0
        vmovsd  (%rdx),         %xmm1
        vmulsd  %xmm1,  %xmm0,  %xmm0
        vaddsd  %xmm0,  %xmm15, %xmm15
        addq    $8,  %rsi
        addq    $8,  %rdx
        decq    %rcx
        jnz     .L_scalar

        /* --- horizontal reduction ------------------------------------------- */
.L_reduce:
        vaddpd  %ymm5, %ymm4, %ymm4         /* acc0+acc1                      */
        vaddpd  %ymm7, %ymm6, %ymm6         /* acc2+acc3                      */
        vaddpd  %ymm6, %ymm4, %ymm4         /* all eight lanes                */

        vextractf128 $1, %ymm4, %xmm0       /* [lo2,hi2] = low/high halves    */
        vaddpd  %xmm0, %xmm4, %xmm0         /* [a0+a2, a1+a3]                 */
        vshufpd $1, %xmm0, %xmm0, %xmm1     /* swap halves                    */
        vaddsd  %xmm1, %xmm0, %xmm0         /* scalar sum of the four lanes   */
        vaddsd  %xmm15, %xmm0, %xmm0        /* plus the scalar tail           */

        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
