/*
 * double dot(long n, const double *x, const double *y)
 *
 * Computes the dot product  sum_{i=0}^{n-1} x[i] * y[i].
 *
 * System V AMD64 calling convention:
 *   rdi = n  (number of elements, n >= 1)
 *   rsi = x  (pointer to first vector)
 *   rdx = y  (pointer to second vector)
 *   return value in xmm0
 *
 * Strategy:
 *   - Scalar loop until both pointers are 32-byte aligned (bounded to 4
 *     iterations since doubles are 8 bytes).
 *   - Main AVX loop: 4 doubles per load, two independent accumulators
 *     to hide latency (8 doubles per iteration).
 *   - Scalar cleanup for the remaining n % 8 elements.
 *
 * Uses only AVX (128/256-bit) instructions, no AVX-512.
 */

    .text
    .globl  dot
    .type   dot, @function

dot:
    /* zero the accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0     /* vector accumulator #1 */
    vxorpd  %ymm1, %ymm1, %ymm1     /* vector accumulator #2 */
    vxorpd  %xmm7, %xmm7, %xmm7     /* scalar accumulator (prologue/tail) */

    xorl    %ecx, %ecx              /* alignment-attempt counter */

.Lalign:
    testq   %rdi, %rdi              /* n == 0 ? */
    jz      .Lhsum
    movq    %rsi, %rax
    orq     %rdx, %rax
    testl   $31, %eax               /* both pointers 32-byte aligned? */
    jz      .LuMain
    cmpl    $4, %ecx                /* bound the prologue to 4 steps */
    je      .LuMain
    incl    %ecx
    /* scalar: acc += x[i] * y[i] */
    vmovsd  (%rsi), %xmm2
    vmulsd  (%rdx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm7, %xmm7
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jz      .Lhsum
    jmp     .Lalign

.LuMain:
    /* main loop: requires n >= 8, 8 doubles per iteration */
    cmpq    $8, %rdi
    jb      .Ltail

    vmovupd (%rsi), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm3
    vmulpd  32(%rdx), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %rdi
    jmp     .LuMain

.Ltail:
    testq   %rdi, %rdi
    jz      .Lhsum
.LtailLoop:
    vmovsd  (%rsi), %xmm2
    vmulsd  (%rdx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm7, %xmm7
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .LtailLoop

.Lhsum:
    /* combine the two vector accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     /* [s0+s2, s1+s3] */
    vpermilpd $1, %xmm0, %xmm1      /* broadcast high lane */
    vaddsd  %xmm1, %xmm0, %xmm0     /* vector part done */

    vaddsd  %xmm7, %xmm0, %xmm0     /* add scalar (prologue + tail) part */

    vzeroupper
    ret

    .size   dot, . - dot
    .section .note.GNU-stack,"",@progbits
