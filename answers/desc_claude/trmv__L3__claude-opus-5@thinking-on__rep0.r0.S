    .text
    .globl  trmv
    .type   trmv, @function

/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 *   rdi = n
 *   rsi = L   (row-major, n x n, lower triangle incl. diagonal used)
 *   rdx = x
 *   rcx = y
 *
 *   y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
 *
 * Only elements with j <= i are ever touched, so the garbage above the
 * diagonal is never read.
 */
trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r8, %r8                /* i = 0                         */
    movq    %rsi, %r9               /* row base = L + i*n*8           */

.Lrow:
    leaq    1(%r8), %r10            /* count = i + 1 elements         */
    vxorpd  %ymm0, %ymm0, %ymm0     /* acc0 = 0                       */
    vxorpd  %ymm1, %ymm1, %ymm1     /* acc1 = 0                       */
    xorq    %r11, %r11              /* j = 0                          */

    movq    %r10, %rax
    subq    $8, %rax                /* limit for 8-wide body          */
    js      .Lblk4                  /* count < 8 -> skip              */

.Lblk8:
    vmovupd (%r9,%r11,8), %ymm2
    vmovupd 32(%r9,%r11,8), %ymm3
    vmulpd  (%rdx,%r11,8), %ymm2, %ymm2
    vmulpd  32(%rdx,%r11,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %r11
    cmpq    %rax, %r11
    jle     .Lblk8

.Lblk4:
    vaddpd  %ymm1, %ymm0, %ymm0

    movq    %r10, %rax
    subq    $4, %rax                /* limit for one 4-wide step      */
    cmpq    %rax, %r11
    jg      .Lhsum

    vmovupd (%r9,%r11,8), %ymm2
    vmulpd  (%rdx,%r11,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r11

.Lhsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0[0] = partial dot product  */

    /* scalar tail: remaining (count - j) elements, 0..3 of them */
    cmpq    %r10, %r11
    jge     .Lstore
.Ltail:
    vmovsd  (%r9,%r11,8), %xmm2
    vmulsd  (%rdx,%r11,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $1, %r11
    cmpq    %r10, %r11
    jl      .Ltail

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    leaq    (%r9,%rdi,8), %r9       /* advance to next row            */
    addq    $1, %r8
    cmpq    %rdi, %r8
    jl      .Lrow

.Ldone:
    vzeroupper
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
