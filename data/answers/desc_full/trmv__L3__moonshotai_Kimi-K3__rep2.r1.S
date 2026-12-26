/* void trmv(long n, const double *L, const double *x, double *y)
 *
 * y = L * x, where L is an n x n row-major lower triangular matrix.
 *
 *   rdi = n
 *   rsi = L
 *   rdx = x
 *   rcx = y
 *
 * For each row i: y[i] = sum_{j=0}^{i} L[i*n + j] * x[j].
 * Row i is contiguous in memory, so the dot product is computed with
 * 4-wide AVX (ymm) blocks plus a scalar tail.  Vector loads never go
 * past column i, so the arbitrary upper-triangle entries are ignored.
 */
    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    testq   %rdi, %rdi
    jle     .Lret
    xorq    %r8, %r8                /* i = 0 */
.Lrow:
    leaq    1(%r8), %r9             /* len = i + 1 */
    movq    %r8, %r10
    imulq   %rdi, %r10              /* i*n */
    leaq    (%rsi,%r10,8), %r10     /* r10 = &L[i*n] */
    movq    %r9, %r11
    andq    $-4, %r11               /* largest multiple of 4 <= len */
    vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator */
    xorq    %rax, %rax              /* j = 0 */

    /* vector part: 4 columns at a time, all with j+3 <= i */
.Lvec:
    cmpq    %r11, %rax
    jae     .Lvecdone
    vmovupd (%r10,%rax,8), %ymm1    /* L[i*n + j .. j+3] */
    vmulpd  (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lvec
.Lvecdone:
    /* horizontal sum of ymm0 into low scalar lane of xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* scalar tail: remaining columns j = (len & ~3) .. i */
.Lsc:
    cmpq    %r9, %rax
    jae     .Lscdone
    vmovsd  (%r10,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lsc
.Lscdone:
    vmovsd  %xmm0, (%rcx,%r8,8)     /* y[i] = result */
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow
.Lret:
    vzeroupper
    ret
    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
