/* call-id: 964403 */
/*
 * double nrm2(long n, const double *x)
 *
 * Returns sqrt(x[0]^2 + x[1]^2 + ... + x[n-1]^2).
 *
 * System V AMD64 ABI (Linux), GNU assembler, AT&T syntax.
 *   arguments: n -> %rdi,  x -> %rsi,  result -> %xmm0
 *
 * Strategy: 256-bit AVX main loop consuming 8 doubles per iteration
 * with two independent 4-lane accumulators, VEX-encoded 128-bit
 * tails for 4/2/1 leftover elements, horizontal reduction, and a
 * single vsqrtsd. Uses only SSE2/AVX (no AVX-512, no FMA, no calls).
 * Loads are unaligned-safe (upd/sd forms); n is fully dynamic.
 */

    .text
    .p2align 4
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    /* Accumulators. ymm0/ymm1 hold 4-lane partial sums, xmm4 collects
       the scalar/2-lane tail contributions so it can be merged later
       without touching the low half of ymm0 (VEX-128 writes zero the
       upper half of the corresponding YMM register). */
    vxorpd  %ymm0, %ymm0, %ymm0     /* acc A: 4 lane partial sums   */
    vxorpd  %ymm1, %ymm1, %ymm1     /* acc B: 4 lane partial sums   */
    vxorpd  %xmm4, %xmm4, %xmm4     /* tail accumulator             */
    movq    %rdi, %rax              /* rax = remaining element count */

.Lloop8:                            /* consume 8 doubles per iteration */
    cmpq    $8, %rax
    jb      .Ltail4
    vmovupd (%rsi), %ymm2
    vmovupd 32(%rsi), %ymm3
    addq    $64, %rsi
    subq    $8, %rax
    vmulpd  %ymm2, %ymm2, %ymm2
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    jmp     .Lloop8

.Ltail4:                            /* 0..7 elements remain */
    testq   $4, %rax                /* 4 more?  -> one 256-bit block */
    jz      .Ltail2
    vmovupd (%rsi), %ymm2
    addq    $32, %rsi
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

.Ltail2:                            /* 2 more? -> one 128-bit block */
    testq   $2, %rax
    jz      .Ltail1
    vmovupd (%rsi), %xmm2
    addq    $16, %rsi
    vmulpd  %xmm2, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm4, %xmm4

.Ltail1:                            /* 1 more? -> scalar */
    testq   $1, %rax
    jz      .Ldone
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4

.Ldone:
    /* Horizontal reduction of the 4-lane accumulators. */
    vaddpd  %ymm1, %ymm0, %ymm0        /* combine the two accumulators  */
    vextractf128 $1, %ymm0, %xmm1      /* xmm1 = { c2, c3 }             */
    vaddpd  %xmm1, %xmm0, %xmm0        /* { c0+c2, c1+c3 }              */
    vaddpd  %xmm4, %xmm0, %xmm0        /* fold in the tail partial sums */
    vunpckhpd %xmm0, %xmm0, %xmm1      /* duplicate high lane           */
    vaddsd  %xmm1, %xmm0, %xmm0        /* total sum of squares          */
    vsqrtsd %xmm0, %xmm0, %xmm0        /* result = sqrt(total)          */

    vzeroupper
    ret

    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
