/* cholesky.S -- In-place Cholesky factorisation of an n x n symmetric matrix.
 *
 *   long cholesky(long n, double *A)
 *
 * A is stored row-major, A[i][j] = A[i*n + j].  Only the lower triangle
 * (j <= i) is read.  On success the lower triangle, diagonal included, is
 * overwritten with the lower Cholesky factor L (positive diagonal), the
 * strictly upper triangle is left untouched, and 0 is returned.  If A is
 * not positive definite, the smallest k for which the leading
 * (k+1)x(k+1) block is not positive definite is detected and k+1 is
 * returned (A may then be partly overwritten).
 *
 * Algorithm (classic left-looking, row by row):
 *   for i = 0 .. n-1:
 *     for j = 0 .. i:
 *       s = A[i][j] - sum over k < j of A[i][k] * A[j][k]
 *       if i == j:
 *           if s <= 0 or NaN: return i + 1
 *           A[i][i] = sqrt(s)
 *       else:
 *           A[i][j] = s / L[j][j]
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.  Uses AVX (no AVX-512,
 * no FMA, no function calls).
 */

    .text
    .p2align 4
    .globl cholesky
    .type  cholesky, @function

/* Register map (all caller-saved):
 *   rdi = n                rsi = A (base)
 *   r10 = i                r11 = j
 *   rcx = &A[i*n] (row i)  rdx = &A[j*n] (row j)
 *   r8  = k                r9  = end of 4-wide vector part
 *   xmm0 = scalar accumulator (s)
 *   xmm3/ymm3 = vector accumulator, xmm1/xmm2/ymm1/ymm2 temporaries */

cholesky:
    xorl    %r10d, %r10d                   /* i = 0 */
.Louter:
    movq    %r10, %rax
    imulq   %rdi, %rax                     /* rax = i * n */
    leaq    (%rsi,%rax,8), %rcx            /* rcx = &A[i*n] */

    xorl    %r11d, %r11d                   /* j = 0 */
.Ljloop:
    vmovsd  (%rcx,%r11,8), %xmm0           /* s = A[i][j] */

    movq    %r11, %rax
    imulq   %rdi, %rax                     /* rax = j * n */
    leaq    (%rsi,%rax,8), %rdx            /* rdx = &A[j*n] */

    /* s -= sum over k = 0 .. j-1 of A[i][k] * A[j][k] */
    vxorpd  %xmm3, %xmm3, %xmm3            /* vector accumulator = 0 (clears ymm3) */
    xorl    %r8d, %r8d                     /* k = 0 */
    movq    %r11, %r9
    andq    $-4, %r9                       /* process 4 lanes at a time while possible */

.Lvloop:
    cmpq    %r9, %r8
    jae     .Lhadd
    vmovupd (%rcx,%r8,8), %ymm1            /* A[i][k..k+3] */
    vmovupd (%rdx,%r8,8), %ymm2            /* A[j][k..k+3] */
    vmulpd  %ymm2, %ymm1, %ymm1            /* ymm1 = A[i][k..] * A[j][k..] */
    vaddpd  %ymm1, %ymm3, %ymm3            /* accumulate */
    addq    $4, %r8
    jmp     .Lvloop

.Lhadd:                                    /* horizontal sum of ymm3 */
    vextractf128 $1, %ymm3, %xmm4          /* upper pair of partial sums */
    vaddpd  %xmm4, %xmm3, %xmm3            /* lanes: s0+s2, s1+s3 */
    vhaddpd %xmm3, %xmm3, %xmm3            /* low lane = vector total */

.Lrem:                                     /* scalar remainder (k >= vector end) */
    cmpq    %r11, %r8
    jae     .Ldotdone
    vmovsd  (%rcx,%r8,8), %xmm1
    vmulsd  (%rdx,%r8,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3            /* accumulate into low lane */
    incq    %r8
    jmp     .Lrem

.Ldotdone:
    vsubsd  %xmm3, %xmm0, %xmm0            /* s -= total (vector part + remainder) */
    cmpq    %r10, %r11
    je      .Ldiag

    /* off-diagonal element: L[i][j] = s / L[j][j] */
    vdivsd  (%rdx,%r11,8), %xmm0, %xmm1
    vmovsd  %xmm1, (%rcx,%r11,8)
    incq    %r11
    jmp     .Ljloop

.Ldiag:
    /* pivot test: require s > 0 (NaN compares unordered, test fails too) */
    vxorpd  %xmm4, %xmm4, %xmm4            /* zero */
    vcomisd %xmm4, %xmm0
    ja      .Ldiagok
    /* not positive definite at leading (i+1)x(i+1) block: return i+1 */
    leaq    1(%r10), %rax
    vzeroupper
    ret
.Ldiagok:
    vsqrtsd %xmm0, %xmm1, %xmm1            /* L[i][i] = sqrt(s) */
    vmovsd  %xmm1, (%rcx,%r10,8)
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Louter

    xorl    %eax, %eax                     /* success: return 0 */
    vzeroupper
    ret

    .size cholesky, .-cholesky

    .section .note.GNU-stack,"",@progbits
