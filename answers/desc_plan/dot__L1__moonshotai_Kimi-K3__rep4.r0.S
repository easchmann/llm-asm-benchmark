/* double dot(long n, const double *x, const double *y)
 *
 * System V AMD64:
 *   rdi = n (long, >= 1)
 *   rsi = x
 *   rdx = y
 *   return value in xmm0
 *
 * Strategy:
 *   - AVX 256-bit path, 4 independent ymm accumulators, unrolled 16
 *     elements per iteration (bound r8 = n & -16).
 *   - 4-wide cleanup loop (bound r9 = n & -4).
 *   - Horizontal reduction, then scalar tail (n & 3 elements).
 *   - Only unaligned loads (vmovupd/vmovsd): no alignment requirement.
 *   - VEX encodings everywhere + vzeroupper: no SSE<->AVX stalls.
 *   - No callee-saved registers touched, no stack usage, no calls.
 *
 * Accuracy note: 4 independent accumulators reorder the summation vs. a
 * strict left-to-right C loop, so results may differ in the low bits
 * (standard trade-off for vectorized dot products).
 */

    .text
    .globl  dot
    .type   dot, @function
dot:
    /* Four 4-lane partial-sum accumulators (also cover n == 0 for free) */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorl    %eax, %eax              /* i = 0 (element index) */
    movq    %rdi, %r8
    andq    $-16, %r8               /* r8 = n16 = n rounded down to mult of 16 */
    movq    %rdi, %r9
    andq    $-4,  %r9               /* r9 = n4  = n rounded down to mult of 4  */

    /* ---- Main loop: 16 elements (128 bytes) per iteration ---- */
    cmpq    %r8, %rax               /* pre-test: skip if trip count is 0 */
    jae     .Lcleanup4
    .p2align 4
.Lmain:
    vmovupd   (%rsi,%rax,8), %ymm4  /* x[i..i+3]   */
    vmulpd    (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi,%rax,8), %ymm5  /* x[i+4..i+7] */
    vmulpd  32(%rdx,%rax,8), %ymm5, %ymm5
    vaddpd    %ymm5, %ymm1, %ymm1

    vmovupd 64(%rsi,%rax,8), %ymm4  /* x[i+8..i+11]  */
    vmulpd  64(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi,%rax,8), %ymm5  /* x[i+12..i+15] */
    vmulpd  96(%rdx,%rax,8), %ymm5, %ymm5
    vaddpd    %ymm5, %ymm3, %ymm3

    addq    $16, %rax
    cmpq    %r8, %rax
    jb      .Lmain

    /* ---- Cleanup loop: 4 elements (32 bytes) per iteration, 0..3 trips ---- */
.Lcleanup4:
    cmpq    %r9, %rax               /* pre-test: skip if no full 256-bit block */
    jae     .Lreduce
.Lloop4:
    vmovupd   (%rsi,%rax,8), %ymm4
    vmulpd    (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0   /* single accumulator is fine here */
    addq    $4, %rax
    cmpq    %r9, %rax
    jb      .Lloop4

    /* ---- Horizontal reduction: 4 accumulators -> scalar in xmm0 ---- */
.Lreduce:
    vaddpd        %ymm1, %ymm0, %ymm0
    vaddpd        %ymm3, %ymm2, %ymm2
    vaddpd        %ymm2, %ymm0, %ymm0      /* one live 256-bit sum */
    vextractf128  $1, %ymm0, %xmm1
    vaddpd        %xmm1, %xmm0, %xmm0      /* 2 live lanes */
    vunpckhpd     %xmm0, %xmm0, %xmm1
    vaddsd        %xmm1, %xmm0, %xmm0      /* lane 0 = total so far */

    /* ---- Scalar tail: handle the remaining n & 3 elements ---- */
    cmpq    %rdi, %rax              /* pre-test: skip if n % 4 == 0 */
    jae     .Ldone
.Ltail:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Ltail

.Ldone:
    vzeroupper                      /* clear dirty upper YMM lanes for caller */
    ret
    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
