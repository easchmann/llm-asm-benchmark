/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * Computes y = L x, where L is an n x n lower triangular matrix stored
 * row-major (element (i,j) at index i*n + j).  Entries above the diagonal
 * are never read.  y[i] = sum_{j=0..i} L[i*n+j] * x[j], i.e. row i is a
 * dot product of the first i+1 elements of row i of L with x.
 *
 * GNU assembler, AT&T syntax, x86-64 System V (Linux).
 * Instructions used: AVX only (no AVX-512, no FMA3).
 *
 * Register usage:
 *   rdi = n (kept), rdx = x (kept), rcx = y (walking write pointer)
 *   r8  = base of current row of L
 *   r9  = m = i+1, number of active elements in current row
 *   r10 = j, element index within the row
 *   rax, r11 = scratch
 *   ymm0..ymm3 = four 4-wide dot-product accumulators (main 16-wide loop)
 *   ymm8 = accumulator for peeled 8-wide chunk, xmm9 = for peeled 4-wide
 *   xmm4..xmm6 = temporaries, xmm5 = scalar tail accumulator
 */

    .text
    .globl  trmv
    .type   trmv, @function
    .p2align 5
trmv:
    testq   %rdi, %rdi
    je      .Lempty                     /* defensive; spec says n >= 1 */

    movq    %rsi, %r8                   /* r8 = &L[0][0]   */
    movq    $1, %r9                     /* r9 = m = 1      */

    .p2align 4
.Lrow_loop:
    xorl    %r10d, %r10d                /* j = 0           */

    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3
    vpxor   %ymm8, %ymm8, %ymm8
    vpxor   %xmm9, %xmm9, %xmm9

    movq    %r9, %rax
    andq    $-16, %rax                  /* limit = m & ~15 */
    je      .Lmid                       /* m < 16: skip main loop */

    .p2align 4
.Lmain:                                 /* 16 elements per iteration */
    vmovupd    (%r8,%r10,8),  %ymm4
    vmulpd     (%rdx,%r10,8), %ymm4, %ymm4
    vaddpd     %ymm4, %ymm0, %ymm0

    vmovupd    32(%r8,%r10,8),  %ymm5
    vmulpd     32(%rdx,%r10,8), %ymm5, %ymm5
    vaddpd     %ymm5, %ymm1, %ymm1

    vmovupd    64(%r8,%r10,8),  %ymm6
    vmulpd     64(%rdx,%r10,8), %ymm6, %ymm6
    vaddpd     %ymm6, %ymm2, %ymm2

    vmovupd    96(%r8,%r10,8),  %ymm7
    vmulpd     96(%rdx,%r10,8), %ymm7, %ymm7
    vaddpd     %ymm7, %ymm3, %ymm3

    addq    $16, %r10
    cmpq    %rax, %r10
    jb      .Lmain

.Lmid:
    /* m - j is now in [0,16); peel one 8-wide and one 4-wide chunk */
    movq    %r9, %r11
    subq    %r10, %r11
    cmpq    $8, %r11
    jb      .Lchk4

    vmovupd    (%r8,%r10,8),  %ymm4
    vmulpd     (%rdx,%r10,8), %ymm4, %ymm4
    vaddpd     %ymm4, %ymm8, %ymm8
    addq    $8, %r10

.Lchk4:
    movq    %r9, %r11
    subq    %r10, %r11
    cmpq    $4, %r11
    jb      .Lreduce

    vmovupd    (%r8,%r10,8),  %xmm6
    vmulpd     (%rdx,%r10,8), %xmm6, %xmm6
    vaddpd     %xmm6, %xmm9, %xmm9
    addq    $4, %r10

.Lreduce:
    /* fold the five vector accumulators into one horizontal total */
    vaddpd     %ymm1, %ymm0, %ymm0
    vaddpd     %ymm3, %ymm2, %ymm2
    vaddpd     %ymm2, %ymm0, %ymm0
    vaddpd     %ymm8, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm4
    vaddpd     %xmm4, %xmm0, %xmm0
    vhaddpd    %xmm0, %xmm0, %xmm0     /* lane0 = total of ymm side */
    vhaddpd    %xmm9, %xmm9, %xmm9     /* lane0 = total of 4-tail   */
    vaddsd     %xmm9, %xmm0, %xmm0     /* fold 4-tail contribution  */

.Ltail:
    vpxor   %xmm5, %xmm5, %xmm5         /* scalar tail: 0..3 elements */
.Ltail_loop:
    cmpq    %r9, %r10
    jae     .Lrow_end
    vmovsd  (%r8,%r10,8),  %xmm6        /* L[i][j]      */
    vmulsd  (%rdx,%r10,8), %xmm6, %xmm6 /* * x[j]       */
    vaddsd  %xmm6, %xmm5, %xmm5
    incq    %r10
    jmp     .Ltail_loop

.Lrow_end:
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)               /* y[i] = dot product */

    addq    $8, %rcx                    /* next output element     */
    leaq    (%r8,%rdi,8), %r8           /* next row: base += n*8   */
    incq    %r9                         /* m = i+1 of next row     */
    cmpq    %r9, %rdi
    jae     .Lrow_loop                  /* while m <= n */

    vzeroupper
    ret

.Lempty:
    ret

    .size   trmv, . - trmv

    .section .note.GNU-stack,"",@progbits
