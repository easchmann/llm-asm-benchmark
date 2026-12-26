    .text
    .globl  mm3
    .type   mm3, @function

/*
 * MMUL:  X(p x q) = Y(p x r) * Z(r x q), row-major doubles, X overwritten.
 *
 *   \preg, \qreg, \rreg : registers holding p, q, r (preserved by the macro)
 *   \Xp, \Yp, \Zp       : operands yielding the base addresses of X, Y, Z
 *
 * Register use inside the macro:
 *   %rbx = i, %r13 = &X[i][0] (steps by 8*q), %r14 = &Y[i][0] (steps by 8*r),
 *   %rbp = k, %r15 = &Z[k][0] (steps by 8*q), %r12 = Z base,
 *   %rax = j, %r10 = q & -4,
 *   ymm0 = broadcast of Y[i][k] (or zero), ymm1/ymm2 = temporaries.
 *
 * Clobbers: %rax, %rbx, %rbp, %r10, %r12-%r15, %ymm0-%ymm2.
 */
.macro MMUL preg, qreg, rreg, Xp, Yp, Zp
    movq    \Xp, %r13
    movq    \Yp, %r14
    movq    \Zp, %r12
    movq    \qreg, %r10
    andq    $-4, %r10               # r10 = q & -4
    xorl    %ebx, %ebx              # i = 0

.Lrow\@:
    /* X[i][0..q) = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax              # j = 0
.Lzv\@:
    cmpq    %r10, %rax
    jae     .Lzt\@
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lzv\@
.Lzt\@:
    cmpq    \qreg, %rax
    jae     .Lzd\@
    vmovsd  %xmm0, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .Lzt\@
.Lzd\@:
    /* for k in [0,r): X[i][j] += Y[i][k] * Z[k][j] */
    xorl    %ebp, %ebp              # k = 0
    movq    %r12, %r15              # r15 = &Z[k][0]
.Lk\@:
    cmpq    \rreg, %rbp
    jae     .Lkd\@
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax              # j = 0
.Ljv\@:
    cmpq    %r10, %rax
    jae     .Ljt\@
    vmovupd (%r13,%rax,8), %ymm1
    vmulpd  (%r15,%rax,8), %ymm0, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Ljv\@
.Ljt\@:
    cmpq    \qreg, %rax
    jae     .Ljd\@
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  (%r15,%rax,8), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .Ljt\@
.Ljd\@:
    addq    $1, %rbp
    leaq    (%r15,\qreg,8), %r15    # next row of Z
    jmp     .Lk\@
.Lkd\@:
    addq    $1, %rbx
    leaq    (%r13,\qreg,8), %r13    # next row of X
    leaq    (%r14,\rreg,8), %r14    # next row of Y
    cmpq    \preg, %rbx
    jb      .Lrow\@
.endm

/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
 * stack at entry: A = 8, B = 16, F = 24, C = 32, D = 40, G = 48 (%rsp)
 */
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    /* stack args now: A = 56, B = 64, F = 72, C = 80, D = 88, G = 96 (%rsp) */

    /* E = A * B : p = ni (rdi), q = nj (rsi), r = nk (rdx) */
    MMUL    %rdi, %rsi, %rdx, %r9, 56(%rsp), 64(%rsp)

    /* F = C * D : p = nj (rsi), q = nl (rcx), r = nm (r8) */
    MMUL    %rsi, %rcx, %r8, 72(%rsp), 80(%rsp), 88(%rsp)

    /* G = E * F : p = ni (rdi), q = nl (rcx), r = nj (rsi) */
    MMUL    %rdi, %rcx, %rsi, 96(%rsp), %r9, 72(%rsp)

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
