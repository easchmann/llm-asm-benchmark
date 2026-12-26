/*
 * cholesky.S - in-place Cholesky factorization of an n x n symmetric matrix.
 *
 * long cholesky(long n, double *A)
 *   A: n x n, row-major, only the lower triangle (including the diagonal)
 *   is read. On success the lower triangle of A is overwritten with the
 *   lower triangular factor L (positive diagonal) such that A = L * L^T,
 *   and 0 is returned. Entries strictly above the diagonal are left
 *   unchanged. If the top-left (k+1) x (k+1) leading block is not positive
 *   definite, k+1 is returned for the smallest such k; A may then be only
 *   partly overwritten.
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * Uses SSE2/AVX only (no AVX-512, no external calls).
 *
 * Algorithm (Cholesky-Banachiewicz, row by row, in place):
 *   for i = 0 .. n-1:
 *     for j = 0 .. i-1:
 *       s = A[i][j] - sum_{k<j} L[i][k] * L[j][k]
 *       L[i][j] = s / L[j][j]
 *     s = A[i][i] - sum_{k<i} L[i][k]^2
 *     if s <= 0: return i+1   (leading block not positive definite)
 *     L[i][i] = sqrt(s)
 */

    .text
    .globl  cholesky
    .type   cholesky, @function

/*
 * Register usage:
 *   rbx : n
 *   r12 : A
 *   r13 : base pointer of row i
 *   r14 : i
 *   r15 : base pointer of row j
 *   r10 : row stride in bytes (n*8)
 *   rdi : j
 *   rax, rcx, rdx, rsi : temporaries
 *   xmm5 : running scalar value s
 *   ymm0/xmm0 : vector dot accumulator, xmm4 : scalar tail accumulator
 *   xmm6 : zero constant for the sign test
 */

cholesky:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx              /* n */
    movq    %rsi, %r12              /* A */
    movq    %rsi, %r13              /* row i base = A (row 0) */
    xorl    %r14d, %r14d            /* i = 0 */
    movq    %rbx, %rax
    shlq    $3, %rax
    movq    %rax, %r10              /* stride = n*8 bytes */

.Louter:                            /* ---- process row i ---- */
    xorl    %edi, %edi              /* j = 0 */
    movq    %r12, %r15              /* row j base = A (row 0) */

.Ljloop:
    cmpq    %r14, %rdi
    jb      .Ljbody
                                /* fall through: diagonal pivot for row i */
    vmovsd  (%r13,%r14,8), %xmm5    /* s = A[i][i] */
    testq   %r14, %r14
    jz      .Ldiag_store            /* i == 0: dot product is empty */

    movq    %r14, %rcx              /* dot length = i */
    movq    %r13, %rdx              /* walk row i from element 0 */
    movq    %r13, %rsi              /* squared with itself */

    vpxor   %xmm0, %xmm0, %xmm0
    vpxor   %xmm4, %xmm4, %xmm4
.Ldvec:
    cmpq    $8, %rcx
    jb      .Ldrem
    vmovupd (%rdx), %ymm1
    vmulpd  (%rsi), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 32(%rdx), %ymm2
    vmulpd  32(%rsi), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $64, %rdx
    addq    $64, %rsi
    subq    $8, %rcx
    jmp     .Ldvec
.Ldrem:
    testq   %rcx, %rcx
    jz      .Lddone
.Ldscal:
    vmovsd  (%rdx), %xmm1
    vmulsd  (%rsi), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rcx
    jnz     .Ldscal
.Lddone:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     /* lanes: [v0+v2, v1+v3] */
    vhaddpd %xmm0, %xmm0, %xmm0     /* both lanes = full vector total */
    vaddsd  %xmm4, %xmm0, %xmm0     /* add scalar-tail total */
    vsubsd  %xmm0, %xmm5, %xmm5     /* s -= dot */

.Ldiag_store:
    vxorpd  %xmm6, %xmm6, %xmm6
    vcomisd %xmm6, %xmm5            /* compare s with 0.0 */
    ja      .Ldiag_ok               /* s > 0 ? */
    leaq    1(%r14), %rax           /* not positive definite: return i+1 */
    jmp     .Lexit
.Ldiag_ok:
    vsqrtsd %xmm5, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%r14,8)    /* store L[i][i] */

    addq    %r10, %r13              /* advance to next row */
    incq    %r14                    /* i++ */
    cmpq    %rbx, %r14
    jb      .Louter

    xorl    %eax, %eax              /* success: return 0 */
.Lexit:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

/*
 * Column step: L[i][j] = (A[i][j] - dot(row i, row j over k<j)) / L[j][j]
 */
.Ljbody:
    vmovsd  (%r13,%rdi,8), %xmm5    /* s = A[i][j] */
    testq   %rdi, %rdi
    jz      .Ljstore                /* j == 0: dot product is empty */

    movq    %rdi, %rcx              /* dot length = j */
    movq    %r13, %rdx              /* walk row i from element 0 */
    movq    %r15, %rsi              /* walk row j from element 0 */

    vpxor   %xmm0, %xmm0, %xmm0
    vpxor   %xmm4, %xmm4, %xmm4
.Ljvec:
    cmpq    $8, %rcx
    jb      .Ljrem
    vmovupd (%rdx), %ymm1
    vmulpd  (%rsi), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 32(%rdx), %ymm2
    vmulpd  32(%rsi), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $64, %rdx
    addq    $64, %rsi
    subq    $8, %rcx
    jmp     .Ljvec
.Ljrem:
    testq   %rcx, %rcx
    jz      .Ljdone
.Ljscal:
    vmovsd  (%rdx), %xmm1
    vmulsd  (%rsi), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rcx
    jnz     .Ljscal
.Ljdone:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     /* lanes: [v0+v2, v1+v3] */
    vhaddpd %xmm0, %xmm0, %xmm0     /* both lanes = full vector total */
    vaddsd  %xmm4, %xmm0, %xmm0     /* add scalar-tail total */
    vsubsd  %xmm0, %xmm5, %xmm5     /* s -= dot */

.Ljstore:
    vdivsd  (%r15,%rdi,8), %xmm5, %xmm5   /* s /= L[j][j] */
    vmovsd  %xmm5, (%r13,%rdi,8)          /* store L[i][j] */
    addq    %r10, %r15                    /* row j base += n */
    incq    %rdi                          /* j++ */
    jmp     .Ljloop

    .size   cholesky, .-cholesky

    .section .note.GNU-stack,"",@progbits
