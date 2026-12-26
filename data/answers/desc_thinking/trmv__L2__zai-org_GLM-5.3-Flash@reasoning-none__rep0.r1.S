/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * y[i] = sum_{j=0..i} L[i*n + j] * x[j]     (L lower triangular, row-major)
 * Entries above the diagonal are never read; only j <= i stays in row i.
 *
 * GNU assembler, AT&T syntax, x86-64 System V (Linux).  AVX (256-bit)
 * only: no AVX-512, no FMA3.  NOTE: %ymm holds 4 doubles, %xmm holds
 * 2 doubles, vmovsd moves 1 double -- all chunk strides match this.
 *
 * Register usage:
 *   rdi = n (kept), rdx = x (kept), rcx = &y[i] (walking output ptr)
 *   r8  = &L[i][0] (row base, advanced by n*8 bytes per row)
 *   r9  = m = i+1, number of valid coefficients in the current row
 *   r10 = j, element index within the row
 *   rax = limit = m & ~15 (end of 16-element blocks)
 *   r11 = scratch (remaining count)
 *   ymm0..ymm3 = four 4-lane accumulators, one per 4-double slice of a
 *                16-element block (slices at byte offsets 0,32,64,96)
 *   ymm4..ymm7 = product temporaries for the main loop
 *   ymm8       = accumulator for the 4-double remainder chunks
 *   xmm4       = horizontal-reduce temporary
 *   xmm5       = scalar accumulator for the final 0..3 elements
 *   xmm6       = scalar temporaries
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

    movq    %r9, %rax
    andq    $-16, %rax                  /* limit = m & ~15 */
    je      .Lrem                       /* m < 16: skip main loop */

    .p2align 4
.Lmain:                                 /* 16 doubles per iteration */
    vmovupd    (%r8,%r10,8),  %ymm4    /* elems j+0..j+3          */
    vmulpd     (%rdx,%r10,8), %ymm4, %ymm4
    vaddpd     %ymm4, %ymm0, %ymm0

    vmovupd    32(%r8,%r10,8),  %ymm5  /* elems j+4..j+7          */
    vmulpd     32(%rdx,%r10,8), %ymm5, %ymm5
    vaddpd     %ymm5, %ymm1, %ymm1

    vmovupd    64(%r8,%r10,8),  %ymm6  /* elems j+8..j+11         */
    vmulpd     64(%rdx,%r10,8), %ymm6, %ymm6
    vaddpd     %ymm6, %ymm2, %ymm2

    vmovupd    96(%r8,%r10,8),  %ymm7  /* elems j+12..j+15        */
    vmulpd     96(%rdx,%r10,8), %ymm7, %ymm7
    vaddpd     %ymm7, %ymm3, %ymm3

    addq    $16, %r10                   /* 16 doubles processed    */
    cmpq    %rax, %r10
    jb      .Lmain

.Lrem:                                  /* remainder: m - j < 16   */
    movq    %r9, %r11
    subq    %r10, %r11                  /* rem = m - j             */
    cmpq    $4, %r11
    jb      .Ltail

    vmovupd    (%r8,%r10,8),  %ymm4    /* one ymm = 4 doubles     */
    vmulpd     (%rdx,%r10,8), %ymm4, %ymm4
    vaddpd     %ymm4, %ymm8, %ymm8
    addq    $4, %r10                    /* advance by exactly 4    */
    jmp     .Lrem

.Ltail:                                 /* 0..3 elements left      */
    vpxor   %xmm5, %xmm5, %xmm5
.Ltail_loop:
    cmpq    %r9, %r10
    jae     .Lreduce
    vmovsd  (%r8,%r10,8),  %xmm6        /* L[i][j]                 */
    vmulsd  (%rdx,%r10,8), %xmm6, %xmm6 /* * x[j]                  */
    vaddsd  %xmm6, %xmm5, %xmm5
    incq    %r10
    jmp     .Ltail_loop

.Lreduce:
    /* Fold the four block accumulators: after the three adds every
     * lane k of ymm0 holds the block slice sum a_k, and
     * a_0+a_1+a_2+a_3 == total of all 16-elements per block.
     * Adding the chunk accumulator into the same lanes keeps the
     * halves disjoint, so one vhaddpd splits them exactly:
     *   lane0 = (a0+...)+(a1+...), high lane = (a2+...)+(a3+...).
     * The vextractf128+vaddsd then yields the grand total once.    */
    vaddpd       %ymm1, %ymm0, %ymm0
    vaddpd       %ymm3, %ymm2, %ymm2
    vaddpd       %ymm2, %ymm0, %ymm0
    vaddpd       %ymm8, %ymm0, %ymm0
    vhaddpd      %ymm0, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm4
    vaddsd       %xmm4, %xmm0, %xmm0    /* lane0 = main + chunks   */
    vaddsd       %xmm5, %xmm0, %xmm0    /* + scalar tail           */

    vmovsd  %xmm0, (%rcx)               /* y[i] = dot product      */

    addq    $8, %rcx                    /* next output element     */
    leaq    (%r8,%rdi,8), %r8           /* next row: base += n*8   */
    incq    %r9                         /* m = i+1 of next row     */
    cmpq    %r9, %rdi
    jae     .Lrow_loop                  /* while m <= n            */

    vzeroupper
    ret

.Lempty:
    ret

    .size   trmv, . - trmv

    .section .note.GNU-stack,"",@progbits
