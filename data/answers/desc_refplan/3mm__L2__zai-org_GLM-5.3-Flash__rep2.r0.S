/* void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * Computes G = (A*B)(C*D), using E = A*B and F = C*D as intermediates.
 * GNU assembler, AT&T syntax, System V AMD64 calling convention, AVX only.
 *
 * Register assignment on entry:
 *   ni = %rdi, nj = %rsi, nk = %rdx, nl = %rcx, nm = %r8, E = %r9
 *   A = 8(%rsp), B = 16(%rsp), F = 24(%rsp), C = 32(%rsp),
 *   D = 40(%rsp), G = 48(%rsp)
 * After pushing the 6 callee-saved registers the stack arguments sit
 * at 56, 64, 72, 80, 88 and 96(%rsp).
 */

    .text
    .globl mm3
    .type mm3, @function

/* MULX p, r, q, X, Y, Z
 * Computes X = Y * Z, where Y is p x r and Z is r x q (row major).
 * X (p x q) is fully written here (zeroed first), so stale contents of
 * E, F and G are harmless.
 *
 * Register usage inside the macro:
 *   %rbx : row index i            (0 .. p-1)
 *   %r13 : pointer to row i of X  (advances 8*q per row)
 *   %r14 : pointer to row i of Y  (advances 8*r per row)
 *   %rbp : inner index k          (0 .. r-1)
 *   %r15 : pointer to row k of Z  (resets to %r12 each row, 8*q per k)
 *   %r12 : start of Z
 *   %rax : column index j
 *   %r10 : q & -4 (length of the vectorizable part of each row)
 *   %ymm0 : broadcast of Y[i][k]
 *   %ymm1, %ymm2 : temporaries
 * The size registers %rdi, %rsi, %rdx, %rcx, %r8 and %r9 are preserved.
 */
.macro MULX p, r, q, X, Y, Z
    movq    \X, %r13
    movq    \Y, %r14
    movq    \Z, %r12
    xorl    %ebx, %ebx                  /* i = 0 */
.Li_start\@:
    cmpq    \p, %rbx
    jae     .Li_end\@                   /* i >= p ? done */

    movq    \q, %r10
    andq    $-4, %r10                   /* r10 = q & ~3 */

    /* zero row i of X (vector part) */
    xorl    %eax, %eax
    vxorps  %ymm1, %ymm1, %ymm1
.Lz_vec\@:
    cmpq    %r10, %rax
    jae     .Lz_scl\@
    vmovups %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lz_vec\@
.Lz_scl\@:                             /* zero row i of X (tail) */
    cmpq    \q, %rax
    jae     .Lz_end\@
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lz_scl\@
.Lz_end\@:

    xorl    %ebp, %ebp                  /* k = 0 */
    movq    %r12, %r15                  /* r15 -> Z row 0 */
.Lk_start\@:
    cmpq    \r, %rbp
    jae     .Lk_end\@                   /* k >= r ? next row */

    vbroadcastsd (%r14,%rbp,8), %ymm0 /* ymm0 = Y[i][k] */

    /* j loop, vector part: X[i][j] += Y[i][k] * Z[k][j] */
    xorl    %eax, %eax
.Lj_vec\@:
    cmpq    %r10, %rax
    jae     .Lj_scl\@
    vmovups (%r13,%rax,8), %ymm1
    vmulpd  (%r15,%rax,8), %ymm0, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lj_vec\@
.Lj_scl\@:                             /* j loop, scalar tail */
    cmpq    \q, %rax
    jae     .Lj_end\@
    vmovsd  (%r14,%rbp,8), %xmm0        /* Y[i][k] */
    vmulsd  (%r15,%rax,8), %xmm0, %xmm2
    vaddsd  (%r13,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .Lj_scl\@
.Lj_end\@:
    incq    %rbp
    leaq    (%r15,\q,8), %r15           /* next row of Z */
    jmp     .Lk_start\@
.Lk_end\@:
    incq    %rbx
    leaq    (%r13,\q,8), %r13           /* next row of X */
    leaq    (%r14,\r,8), %r14           /* next row of Y */
    jmp     .Li_start\@
.Li_end\@:
.endm

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* E = A * B : p = ni, r = nk, q = nj */
    MULX    %rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp)

    /* F = C * D : p = nj, r = nm, q = nl */
    MULX    %rsi, %r8, %rcx, 72(%rsp), 80(%rsp), 88(%rsp)

    /* G = E * F : p = ni, r = nj, q = nl */
    MULX    %rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp)

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

    .size mm3, . - mm3
