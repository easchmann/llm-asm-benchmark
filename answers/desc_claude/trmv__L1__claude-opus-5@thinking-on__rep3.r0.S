/* trmv: y[i] = sum_{j<=i} L[i][j] * x[j]
 * void trmv(long n, const double *L, const double *x, double *y)
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *
 * Only the lower triangle (including diagonal) of each row is touched:
 * the vector loops are limited to the largest multiple of 4 (or 8) that
 * is <= i+1, so no element at or past the diagonal+1 is ever loaded.
 */
    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    test    %rdi, %rdi
    jle     .Lret                   /* nothing to do for n <= 0 */

    xorl    %r8d, %r8d              /* i = 0                      */
    movq    %rsi, %rax              /* row pointer = L + i*n*8    */

.Lrow:
    leaq    1(%r8), %r9             /* len = i + 1                */
    xorl    %r10d, %r10d            /* j = 0                      */
    vxorpd  %ymm0, %ymm0, %ymm0     /* acc0 = 0                   */
    vxorpd  %ymm1, %ymm1, %ymm1     /* acc1 = 0                   */

    /* ---- main loop: 8 doubles per iteration ---- */
    movq    %r9, %r11
    andq    $-8, %r11               /* n8 = len & ~7              */
    testq   %r11, %r11
    jz      .Lafter8
.Lloop8:
    vmovupd (%rax,%r10,8), %ymm2
    vmovupd 32(%rax,%r10,8), %ymm3
    vmulpd  (%rdx,%r10,8), %ymm2, %ymm2
    vmulpd  32(%rdx,%r10,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %r10
    cmpq    %r11, %r10
    jb      .Lloop8
.Lafter8:
    vaddpd  %ymm1, %ymm0, %ymm0

    /* ---- at most one 4-wide step ---- */
    movq    %r9, %r11
    andq    $-4, %r11               /* n4 = len & ~3              */
    cmpq    %r11, %r10
    jae     .Lhsum
    vmovupd (%rax,%r10,8), %ymm2
    vmulpd  (%rdx,%r10,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r10

.Lhsum:
    /* horizontal sum of ymm0 into xmm0 (scalar) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* ---- scalar remainder (0..3 elements) ---- */
    cmpq    %r9, %r10
    jae     .Lstore
.Lscalar:
    vmovsd  (%rax,%r10,8), %xmm2
    vmulsd  (%rdx,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r10
    cmpq    %r9, %r10
    jb      .Lscalar

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    leaq    (%rax,%rdi,8), %rax     /* next row: += n*8           */
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow

    vzeroupper
.Lret:
    ret
    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
