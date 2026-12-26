/*
 * double nrm2(long n, const double *x);
 *
 * Computes sqrt( sum_{i=0}^{n-1} x[i]*x[i] ) with the System V x86-64 ABI:
 *   n -> rdi, x -> rsi, result -> xmm0.
 *
 * Strategy: vectorized body of n & ~3 elements (4 lanes per accumulator,
 * two accumulators for ILP), scalar remainder for n & 3 elements, then a
 * horizontal reduction and the final square root.
 *
 * Only SSE2/AVX(1) instructions are used. No calls, no stack usage,
 * only caller-saved registers are clobbered.
 */
    .text
    .globl  nrm2
    .type   nrm2, @function
    .p2align 4
nrm2:
    /* Trivial guard (the spec guarantees n >= 1, but be safe). */
    testq   %rdi, %rdi
    jle     .Lzero

    /* Split n into a vector body (multiple of 4) and a scalar tail. */
    movq    %rdi, %rcx              /* rcx = n                  */
    movl    %edi, %r8d
    andl    $3, %r8d                /* r8d = n & 3 (tail count) */
    andq    $-4, %rcx               /* rcx = body count         */

    xorl    %eax, %eax              /* i = 0                    */
    vpxor   %xmm1, %xmm1, %xmm1     /* accA = {0,0,0,0}         */
    vpxor   %xmm4, %xmm4, %xmm4     /* accB = {0,0,0,0}         */

    /* ---- 8 doubles per iteration (two 4-lane accumulators) ---- */
    leaq    -8(%rcx), %r9
    cmpq    %r9, %rax
    jg      .Lwidth4
.Lloop8:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2     /* squares of x[i..i+3]   */
    vmovupd 32(%rsi,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm3, %ymm3     /* squares of x[i+4..i+7] */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm4, %ymm4
    addq    $8, %rax
    cmpq    %r9, %rax
    jle     .Lloop8

    /* ---- 4 doubles per iteration for the remaining body ---- */
.Lwidth4:
    leaq    -4(%rcx), %r9
    cmpq    %r9, %rax
    jg      .Ltail
.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rax
    cmpq    %r9, %rax
    jle     .Lloop4

    /* ---- scalar tail (0..3 elements) ---- */
.Ltail:
    testl   %r8d, %r8d
    je      .Lreduce
    vpxor   %xmm5, %xmm5, %xmm5     /* scalar accumulator s = 0 */
.Ltail_loop:
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2     /* x[i]*x[i] */
    vaddsd  %xmm2, %xmm5, %xmm5     /* s += x[i]*x[i] */
    incq    %rax
    decl    %r8d
    jne     .Ltail_loop

    /* ---- horizontal reduction of the two accumulators ---- */
.Lreduce:
    vaddpd       %ymm4, %ymm1, %ymm1    /* lane-wise add the two accumulators */
    vextractf128 $1, %ymm1, %xmm2        /* xmm2 = high pair of lanes  */
    vaddpd       %xmm2, %xmm1, %xmm2     /* pairwise add of both pairs */
    vhaddpd      %xmm2, %xmm2, %xmm2     /* full sum in the low lane   */
    vaddsd       %xmm5, %xmm2, %xmm0     /* add the scalar tail sum    */
    vsqrtsd      %xmm0, %xmm0, %xmm0     /* result = sqrt(total)       */
    ret

.Lzero:
    vpxor   %xmm0, %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
