/*
 * mm3.S — GNU assembler, AT&T syntax, x86-64 System V.
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * G = (A*B)*(C*D), computed as E = A*B, F = C*D, then G = E*F.
 *
 * Correction vs. the plan: the sizes do NOT stay in rdi/rsi/rdx/rcx/r8
 * throughout — the shared loop nest uses rcx (X base), r8/r9 (Y/Z bases)
 * and rdi/rsi (p/q), so a size read in register form after a previous
 * product is garbage. All values needed by more than the first product
 * (ni, nj, nl, nm, E) are spilled right after the callee-saved saves and
 * every MATMUL gets its sizes/pointers via spill slots or still-live
 * registers (rdx = nk is only consumed by product (a), which runs first).
 */

    .text
    .p2align 4
    .globl mm3
    .type  mm3, @function

/*
 * MATMUL X, Y, Z, P, R, Q
 *   X (P x Q) = Y (P x R) * Z (R x Q), row-major doubles.
 *   Register usage inside:
 *     rdi = p, rsi = q, rdx = r, rcx = X, r8 = Y, r9 = Z
 *     rbx = i, rbp = k, rax = j
 *     r13 = row i of X (+= 8*q), r14 = row i of Y (+= 8*r)
 *     r15 = row k of Z (restarts at Z each i, += 8*q)
 *     r10 = q & -4, r11 = 8*q, ymm0 broadcast, ymm1/ymm2 temps
 *   All size/pointer inputs are memory or register operands that are
 *   consumed before the registers they live in are reused.
 */
.macro MATMUL X, Y, Z, P, R, Q
    movq    \R, %rdx               /* r = inner dimension */
    movq    \P, %rdi               /* p = rows of X */
    movq    \Q, %rsi               /* q = columns of X/Z */
    movq    \X, %rcx               /* X base */
    movq    \Y, %r8                /* Y base */
    movq    \Z, %r9                /* Z base */
    movq    %rsi, %r10
    andq    $-4, %r10              /* r10 = q & -4 (vector reach) */
    movq    %rsi, %r11
    shlq    $3, %r11               /* r11 = 8*q */
    movq    %rcx, %r13             /* row i of X */
    movq    %r8,  %r14             /* row i of Y */
    xorl    %ebx, %ebx             /* i = 0 */

1:  /* ---- zero row i of X (contents undefined) ---- */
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

4:  /* ---- X[i][j] += Y[i][k] * Z[k][j] for all j ---- */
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
    pushq   %rdi                   /* ni  -> 32(%rsp) */
    pushq   %rsi                   /* nj  -> 24(%rsp) */
    pushq   %rcx                   /* nl  -> 16(%rsp) */
    pushq   %r8                    /* nm  ->  8(%rsp) */
    pushq   %r9                    /* E   ->  0(%rsp) */
    /* rsp = entry_rsp - 88, entry_rsp = rsp + 88.
     * Stack arguments on entry: A=entry+8, B=+16, F=+24, C=+32, D=+40, G=+48,
     * i.e. A=96(%rsp), B=104, F=112, C=120, D=128, G=136(%rsp). */

    /* a) E (ni x nj) = A (ni x nk) * B (nk x nj)
     *    rdx still holds nk here; ni/nj are read from the spill slots. */
    MATMUL  %r9, 96(%rsp), 104(%rsp), 32(%rsp), %rdx, 24(%rsp)

    /* b) F (nj x nl) = C (nj x nm) * D (nm x nl) */
    MATMUL  112(%rsp), 120(%rsp), 128(%rsp), 24(%rsp), 8(%rsp), 16(%rsp)

    /* c) G (ni x nl) = E (ni x nj) * F (nj x nl) */
    MATMUL  136(%rsp), 0(%rsp), 112(%rsp), 32(%rsp), 24(%rsp), 16(%rsp)

    popq    %r9
    popq    %r8
    popq    %rcx
    popq    %rsi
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
