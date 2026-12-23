/*
 * mm3.S — GNU assembler, AT&T syntax, x86-64 System V.
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * Computes G = (A*B)*(C*D), using E = A*B and F = C*D as intermediates.
 *
 * Note vs. the original plan: the plan claims the sizes stay in
 * rdi/rsi/rdx/rcx/r8 throughout, but the shared loop-nest needs those
 * registers as working registers for all three products, so "ni" and the
 * pointer "E" would be clobbered before the third product needs them.
 * Fixed by pushing ni and E on the stack right after the callee-saved
 * saves; this shifts the stack-argument offsets to 72..112(%rsp) and puts
 * ni at 8(%rsp) and E at 0(%rsp).
 */

    .text
    .p2align 4
    .globl mm3
    .type  mm3, @function

/*
 * MATMUL X, Y, Z, P, R, Q
 *   X (P x Q) = Y (P x R) * Z (R x Q), row-major, doubles.
 *
 * Register usage (System V):
 *   rdi = p (row count)          rsi = q (column count)
 *   rdx = r (inner dimension)    rcx = X base
 *   r8  = Y base                 r9  = Z base
 *   rbx = i (row index)          rbp = k (inner index)
 *   r13 = row i of X (+= 8*q)    r14 = row i of Y (+= 8*r)
 *   r15 = row k of Z (+= 8*q)    r12 = Z base copy
 *   rax = j (column index)       r10 = q & -4
 *   r11 = 8*q                    ymm0 = broadcast Y[i][k], ymm1/ymm2 temps
 */
.macro MATMUL X, Y, Z, P, R, Q
    movq    \P, %rdi
    movq    \R, %rdx
    movq    \Q, %rsi
    movq    \X, %rcx
    movq    \Y, %r8
    movq    \Z, %r9
    movq    %rsi, %r10
    andq    $-4, %r10              /* r10 = q & -4 (vector reach) */
    movq    %rsi, %r11
    shlq    $3, %r11               /* r11 = 8*q */
    movq    %rcx, %r13             /* row i of X */
    movq    %r8,  %r14             /* row i of Y */
    xorl    %ebx, %ebx             /* i = 0 */

1:  /* ---- zero row i of X (its prior contents are undefined) ---- */
    vpxor   %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
2:  cmpq    %r10, %rax
    jae     3f
    vmovups %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     2b
3:  cmpq    %rsi, %rax
    jae     4f
    movq    $0, (%r13,%rax,8)      /* scalar tail */
    incq    %rax
    jmp     3b

4:  /* ---- row update: X[i][j] += Y[i][k] * Z[k][j] for all j ---- */
    xorl    %ebp, %ebp             /* k = 0 */
5:  cmpq    %rdx, %rbp
    jae     8f
    vbroadcastsd (%r14,%rbp,8), %ymm0
    movq    %r9, %r15              /* row k of Z */
    xorl    %eax, %eax
6:  cmpq    %r10, %rax
    jae     7f
    vmovups (%r13,%rax,8), %ymm1
    vmulpd  (%r15,%rax,8), %ymm0, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     6b
7:  cmpq    %rsi, %rax
    jae     9f
    vmovsd  (%r13,%rax,8), %xmm1   /* scalar tail */
    vmulsd  (%r15,%rax,8), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     7b
9:  addq    %r11, %r15             /* next row of Z */
    incq    %rbp
    jmp     5b

8:  /* ---- next row i ---- */
    addq    %r11, %r13             /* row i of X += 8*q */
    leaq    (%r14,%rdx,8), %r14    /* row i of Y += 8*r */
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      1b
.endm

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rdi                   /* save ni for the third product */
    pushq   %r9                    /* save E pointer for the third product */

    /* On entry: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E.
     * After the eight pushes the stack arguments are:
     * A=72(%rsp), B=80, F=88, C=96, D=104, G=112; ni=8(%rsp); E=0(%rsp). */

    /* a) E (ni x nj) = A (ni x nk) * B (nk x nj) */
    MATMUL  %r9, 72(%rsp), 80(%rsp), %rdi, %rdx, %rsi

    /* b) F (nj x nl) = C (nj x nm) * D (nm x nl) */
    MATMUL  88(%rsp), 96(%rsp), 104(%rsp), %rsi, %r8, %rcx

    /* c) G (ni x nl) = E (ni x nj) * F (nj x nl) */
    MATMUL  112(%rsp), 0(%rsp), 88(%rsp), 8(%rsp), %rdi, %rsi

    popq    %r9
    popq    %rdi
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
    .size mm3, .-mm3
