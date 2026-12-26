    .text
    .globl  nrm2
    .type   nrm2, @function
    .p2align 4

/* double nrm2(long n, const double *x)
 *  %rdi = n (>= 1), %rsi = x  -> result in %xmm0
 *
 * n is decomposed as n = 8*k + 4*j + r, with
 *   k = n >> 3,  j = (n >> 2) & 1,  r = n & 3,
 * handled by three phases: an 8-double AVX loop, an optional
 * 4-double block, and a scalar tail of 0..3 elements.
 *
 * Leaf function: no stack frame, no calls, no callee-saved registers.
 */
nrm2:
    /* ---- phase 0: setup ------------------------------------------ */
    movl    %edi, %edx
    shrl    $2, %edx
    andl    $1, %edx            /* j  = (n >> 2) & 1  (0 or 1)         */
    movq    %rdi, %rcx
    shrq    $3, %rcx            /* k  = n >> 3                        */
    andl    $3, %edi            /* r  = n & 3          (counter in rdi) */

    vxorpd  %ymm0, %ymm0, %ymm0 /* accumulator A (4 lane sums)        */
    vxorpd  %ymm1, %ymm1, %ymm1 /* accumulator B (4 lane sums)        */
    vxorpd  %xmm4, %xmm4, %xmm4 /* scalar tail sum (= 0.0)            */

    testq   %rcx, %rcx
    jz      .L4block            /* k == 0: n <= 7                     */

    /* ---- phase 1: main loop, 8 doubles (64 bytes) per iteration ---- */
    .p2align 4
.Lloop8:
    vmovupd (%rsi), %ymm2       /* x[8i+0 .. 8i+3]  (unaligned)       */
    vmovupd 32(%rsi), %ymm3     /* x[8i+4 .. 8i+7]                   */
    vmulpd  %ymm2, %ymm2, %ymm2
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $64, %rsi
    decq    %rcx
    jnz     .Lloop8

    /* ---- phase 2: optional leftover block of 4 doubles ------------ */
.L4block:
    testl   %edx, %edx
    jz      .Ltail
    vmovupd (%rsi), %ymm2       /* x[8k+0 .. 8k+3]                   */
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rsi

    /* ---- phase 3: scalar tail, r = n & 3 elements ----------------- */
.Ltail:
    testq   %rdi, %rdi
    jz      .Lreduce
    .p2align 4
.Ltailloop:
    vmovsd  (%rsi), %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    addq    $8, %rsi
    decq    %rdi
    jnz     .Ltailloop

    /* ---- reduction and sqrt -------------------------------------- */
.Lreduce:
    vaddpd      %ymm1, %ymm0, %ymm0      /* 4 lane sums              */
    vextractf128 $1, %ymm0, %xmm1        /* fold top 128-bit lane    */
    vaddpd      %xmm1, %xmm0, %xmm0      /* 2 lane sums              */
    vhaddpd     %xmm0, %xmm0, %xmm0      /* total vector sum         */
    vaddsd      %xmm4, %xmm0, %xmm0      /* + scalar tail sum        */
    vsqrtsd     %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
