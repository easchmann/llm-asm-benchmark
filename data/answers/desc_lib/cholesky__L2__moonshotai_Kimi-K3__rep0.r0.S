/* cholesky.S
 *
 * long cholesky(long n, double *A)
 *
 * Cholesky factorization A = L L^T.  A is n x n, row-major, only the
 * lower triangle (i >= j) is read; on success the lower triangle is
 * overwritten with L and 0 is returned.  On failure k+1 is returned,
 * where k is the smallest index such that the leading (k+1)x(k+1)
 * principal submatrix is not positive definite.
 *
 * System V AMD64:  %rdi = n, %rsi = A, return value in %rax.
 * Uses AVX2 (256-bit) for the inner dot products, no function calls.
 */

    .text
    .globl  cholesky
    .type   cholesky, @function
cholesky:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* r12 = n                    */
    movq    %rsi, %r13              /* r13 = A base pointer       */
    xorq    %r14, %r14              /* r14 = j = 0                */

.Ljloop:
    cmpq    %r12, %r14
    jge     .Ldone_ok               /* all columns done -> return 0 */

    /* r15 = &A[j*n]  (row j) */
    movq    %r14, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r15

    /* ---- diagonal: sum = sum_{m<j} L[j][m]^2 ---- */
    xorq    %rcx, %rcx              /* m = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0     /* 4-wide accumulator */
.Ldiag4:
    leaq    4(%rcx), %rax
    cmpq    %r14, %rax              /* m+4 > j ? */
    jg      .Ldiag_red
    vmovupd (%r15,%rcx,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    movq    %rax, %rcx
    jmp     .Ldiag4
.Ldiag_red:                         /* horizontal sum of ymm0 -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Ldiag1:                            /* scalar remainder */
    cmpq    %r14, %rcx
    jge     .Ldiag_chk
    vmovsd  (%r15,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Ldiag1
.Ldiag_chk:
    vmovsd  (%r15,%r14,8), %xmm2    /* A[j][j] */
    vsubsd  %xmm0, %xmm2, %xmm2     /* d = A[j][j] - sum */
    vxorpd  %xmm3, %xmm3, %xmm3
    vucomisd %xmm3, %xmm2           /* d > 0 ? (also rejects NaN) */
    jbe     .Lfail
    vsqrtsd %xmm2, %xmm2, %xmm2     /* L[j][j] = sqrt(d) */
    vmovsd  %xmm2, (%r15,%r14,8)

    /* ---- column below the diagonal: i = j+1 .. n-1 ---- */
    leaq    1(%r14), %rbx           /* rbx = i */
.Liloop:
    cmpq    %r12, %rbx
    jge     .Ljnext

    /* rbp = &A[i*n]  (row i) */
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rbp

    /* sum = sum_{m<j} L[i][m] * L[j][m] */
    xorq    %rcx, %rcx              /* m = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0
.Ldot4:
    leaq    4(%rcx), %rax
    cmpq    %r14, %rax              /* m+4 > j ? */
    jg      .Ldot_red
    vmovupd (%rbp,%rcx,8), %ymm1
    vmulpd  (%r15,%rcx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    movq    %rax, %rcx
    jmp     .Ldot4
.Ldot_red:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Ldot1:                             /* scalar remainder */
    cmpq    %r14, %rcx
    jge     .Ldot_fin
    vmovsd  (%rbp,%rcx,8), %xmm1
    vmulsd  (%r15,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Ldot1
.Ldot_fin:
    vmovsd  (%rbp,%r14,8), %xmm4    /* A[i][j] */
    vsubsd  %xmm0, %xmm4, %xmm4     /* A[i][j] - sum */
    vdivsd  %xmm2, %xmm4, %xmm4     /* / L[j][j] */
    vmovsd  %xmm4, (%rbp,%r14,8)    /* store L[i][j] */

    incq    %rbx
    jmp     .Liloop

.Ljnext:
    incq    %r14
    jmp     .Ljloop

.Ldone_ok:
    xorl    %eax, %eax              /* success: return 0 */
    jmp     .Lepilogue
.Lfail:
    leaq    1(%r14), %rax           /* failure: return j+1 */
.Lepilogue:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
/* call-id: 051881 */
