/*
 *  long cholesky(long n, double *A);
 *
 *  Cholesky factorisation A = L*L^T of the symmetric positive definite
 *  matrix A of order n (row major, n >= 1).  Only the lower triangle
 *  (diagonal included) of A is read; it is overwritten in place with the
 *  lower triangular factor L.  The part above the diagonal is untouched.
 *
 *  Returns 0 on success, otherwise k+1 where k is the smallest index such
 *  that the leading (k+1)x(k+1) block of A is not positive definite.
 *
 *  GNU as, AT&T syntax, Linux x86-64 SysV.  No other routine is called.
 *  SSE2/AVX/AVX2 only (no FMA, no AVX-512).
 *
 *  Algorithm (k = 0 .. n-1):
 *      d       = A[k][k] - sum(j<k) L[k][j]*L[k][j]
 *      if (!(d > 0.0)) return k+1;          (also catches NaN)
 *      L[k][k] = sqrt(d)
 *      for i = k+1 .. n-1
 *          s       = A[i][k] - sum(j<k) L[i][j]*L[k][j]
 *          L[i][k] = s / L[k][k]
 */

    .text
    .globl  cholesky
    .type   cholesky, @function

/*
 * DOTP p, q, cnt, dst
 *     dst <- sum_{j=0}^{cnt-1} p[j] * q[j]     (scalar result in lane 0)
 * Destroys p, q and cnt.  Uses ymm8-ymm12 and xmm13 as scratch.
 * On exit p and q point just past the processed cnt elements, i.e. they
 * have been advanced by cnt*8 bytes.
 */
    .macro  DOTP p, q, cnt, dst
    vpxor   %ymm8,  %ymm8,  %ymm8
    vpxor   %ymm9,  %ymm9,  %ymm9
    vpxor   %ymm10, %ymm10, %ymm10
    vpxor   %ymm11, %ymm11, %ymm11
    vxorpd  %xmm13, %xmm13, %xmm13
    cmpq    $16, \cnt
    jb      2f
1:
    vmovupd (\p), %ymm12
    vmulpd  (\q), %ymm12, %ymm12
    vaddpd  %ymm12, %ymm8, %ymm8
    vmovupd 32(\p), %ymm12
    vmulpd  32(\q), %ymm12, %ymm12
    vaddpd  %ymm12, %ymm9, %ymm9
    vmovupd 64(\p), %ymm12
    vmulpd  64(\q), %ymm12, %ymm12
    vaddpd  %ymm12, %ymm10, %ymm10
    vmovupd 96(\p), %ymm12
    vmulpd  96(\q), %ymm12, %ymm12
    vaddpd  %ymm12, %ymm11, %ymm11
    addq    $128, \p
    addq    $128, \q
    subq    $16, \cnt
    cmpq    $16, \cnt
    jae     1b
2:
    cmpq    $4, \cnt
    jb      4f
3:
    vmovupd (\p), %ymm12
    vmulpd  (\q), %ymm12, %ymm12
    vaddpd  %ymm12, %ymm8, %ymm8
    addq    $32, \p
    addq    $32, \q
    subq    $4, \cnt
    cmpq    $4, \cnt
    jae     3b
4:
    testq   \cnt, \cnt
    jz      6f
5:
    vmovsd  (\p), %xmm12
    vmulsd  (\q), %xmm12, %xmm12
    vaddsd  %xmm12, %xmm13, %xmm13
    addq    $8, \p
    addq    $8, \q
    decq    \cnt
    jnz     5b
6:
    vaddpd  %ymm9,  %ymm8, %ymm8
    vaddpd  %ymm10, %ymm8, %ymm8
    vaddpd  %ymm11, %ymm8, %ymm8
    vextractf128 $1, %ymm8, %xmm12
    vaddpd  %xmm12, %xmm8, %xmm8
    vunpckhpd %xmm8, %xmm8, %xmm12
    vaddsd  %xmm12, %xmm8, %xmm8
    vaddsd  %xmm13, %xmm8, \dst
    .endm

    .p2align 4
cholesky:
    testq   %rdi, %rdi                 /* n <= 0 : nothing to do */
    jle     .Lret0

    movq    %rdi, %r10                 /* r10 = n                       */
    leaq    (,%rdi,8), %r11            /* r11 = row stride in bytes     */
    movq    %rsi, %r8                  /* r8  = rowk = &A[k][0]         */
    xorl    %r9d, %r9d                 /* r9  = k = 0                   */

.Lkloop:
    cmpq    %r10, %r9
    jge     .Lret0

    /* ---- diagonal: d = A[k][k] - sum(j<k) L[k][j]^2 ---- */
    movq    %r8, %rdx
    movq    %r8, %rsi
    movq    %r9, %rcx
    DOTP    %rdx, %rsi, %rcx, %xmm0
    /* rdx now points at A[k][k] */

    vmovsd  (%rdx), %xmm1              /* xmm1 = A[k][k]               */
    vsubsd  %xmm0, %xmm1, %xmm1        /* xmm1 = d                     */
    vpxor   %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm1              /* d <= 0 or NaN ?              */
    jbe     .Lfail
    vsqrtsd %xmm1, %xmm1               /* xmm1 = sqrt(d) = L[k][k]     */
    vmovsd  %xmm1, (%rdx)
    vmovaps %xmm1, %xmm15              /* xmm15 = L[k][k] (kept)       */

    /* ---- column: L[i][k] = (A[i][k] - sum(j<k) L[i][j]*L[k][j]) / L[k][k] */
    leaq    1(%r9), %rdi               /* rdi = i = k+1                */
    leaq    (%r8,%r11), %rax           /* rax = rowi = &A[i][0]        */
.Licol:
    cmpq    %r10, %rdi
    jge     .Licolend

    movq    %r9, %rcx                  /* j count = k                  */
    movq    %rax, %rdx
    movq    %r8, %rsi
    DOTP    %rdx, %rsi, %rcx, %xmm0
    /* rdx now points at A[i][k] */

    vmovsd  (%rdx), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1        /* xmm1 = s                     */
    vdivsd  %xmm15, %xmm1, %xmm1       /* xmm1 = s / L[k][k]           */
    vmovsd  %xmm1, (%rdx)

    addq    %r11, %rax                 /* next row                     */
    incq    %rdi
    jmp     .Licol
.Licolend:

    addq    %r11, %r8                  /* next row of L                */
    incq    %r9                        /* next k                       */
    jmp     .Lkloop

.Lfail:
    leaq    1(%r9), %rax               /* return k+1                   */
    vzeroupper
    ret

.Lret0:
    xorl    %eax, %eax                 /* return 0                     */
    vzeroupper
    ret

    .size   cholesky, .-cholesky

    .section .note.GNU-stack,"",@progbits
