    .text
    .globl trmv
    .type trmv, @function

/* void trmv(long n, const double *L, const double *x, double *y)
 *
 * %rdi = n, %rsi = L, %rdx = x, %rcx = y
 *
 * y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 *
 * Lower-triangular matrix-vector product.  Each row i is treated as a
 * dot product of length i+1, vectorized with AVX (16 doubles per
 * iteration with 4 accumulators, then 4-double chunks, then a scalar
 * tail).  Only entries with j <= i are ever touched.
 */
trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %r8           /* r8 = &L[i][0] (row pointer)      */
    xorl    %r9d, %r9d          /* r9 = i                           */

.Lrow:
    leaq    1(%r9), %r11        /* r11 = m = i+1 (row length)       */
    xorl    %r10d, %r10d        /* r10 = j                          */

    vxorpd  %ymm0, %ymm0, %ymm0 /* four partial-sum accumulators    */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* main loop: 16 doubles per iteration */
    movq    %r11, %rax
    andq    $-16, %rax          /* limit = m rounded down to 16     */
.Lvec16:
    cmpq    %rax, %r10
    jae     .Lreduce4
    vmovupd (%r8,%r10,8), %ymm4
    vmulpd  (%rdx,%r10,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 32(%r8,%r10,8), %ymm5
    vmulpd  32(%rdx,%r10,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd 64(%r8,%r10,8), %ymm6
    vmulpd  64(%rdx,%r10,8), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmovupd 96(%r8,%r10,8), %ymm7
    vmulpd  96(%rdx,%r10,8), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $16, %r10
    jmp     .Lvec16

.Lreduce4:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    /* 4-double chunks (0 to 3 iterations) */
    movq    %r11, %rax
    andq    $-4, %rax           /* limit = m rounded down to 4      */
.Lvec4:
    cmpq    %rax, %r10
    jae     .Lhsum
    vmovupd (%r8,%r10,8), %ymm4
    vmulpd  (%rdx,%r10,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Lvec4

.Lhsum:
    /* horizontal sum of ymm0 into xmm0 (scalar) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* scalar tail (0 to 3 elements) */
.Ltail:
    cmpq    %r11, %r10
    jae     .Lstore
    vmovsd  (%r8,%r10,8), %xmm1
    vmulsd  (%rdx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .Ltail

.Lstore:
    vmovsd  %xmm0, (%rcx,%r9,8) /* y[i] = sum                       */
    leaq    (%r8,%rdi,8), %r8   /* advance row pointer by n doubles */
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lrow

.Ldone:
    vzeroupper
    ret
    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
