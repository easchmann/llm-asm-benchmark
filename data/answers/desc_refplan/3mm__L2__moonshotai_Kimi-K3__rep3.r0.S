/* mm3.S
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * Computes G = (A*B)*(C*D), using E and F as scratch for A*B and C*D.
 *
 * System V argument layout:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
 *   on entry:  A=8(%rsp)  B=16(%rsp) F=24(%rsp)
 *              C=32(%rsp) D=40(%rsp) G=48(%rsp)
 * after pushing 6 callee-saved registers (48 bytes):
 *              A=56(%rsp) B=64(%rsp) F=72(%rsp)
 *              C=80(%rsp) D=88(%rsp) G=96(%rsp)
 * The size registers rdi/rsi/rdx/rcx/r8 and r9 are never written.
 */

    .text
    .globl  mm3
    .type   mm3, @function

/*
 * MUL: X(p x q) = Y(p x r) * Z(r x q), all row-major.
 *   PREG = p, RREG = r, QREG = q  (live argument registers, preserved)
 *   XSRC, YSRC, ZSRC = base addresses (register or stack slot)
 *
 *   rbx = i, rbp = k, rax = j
 *   r13 = &X[i][0] (advances 8*q), r14 = &Y[i][0] (advances 8*r),
 *   r15 = &Z[k][0] (reset to Z each i, advances 8*q), r12 = Z base,
 *   r10 = q & -4
 *   ymm0 = broadcast Y[i][k], ymm1/ymm2 = scratch
 */
.macro MUL PREG, RREG, QREG, XSRC, YSRC, ZSRC
    movq    \XSRC, %r13
    movq    \YSRC, %r14
    movq    \ZSRC, %r12
    movq    \QREG, %r10
    andq    $-4, %r10
    xorl    %ebx, %ebx                  /* i = 0 */
.Li\@:
    /* zero row i of X (contents are undefined / scratch) */
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax                  /* j = 0 */
.Lz4\@:
    cmpq    %r10, %rax
    jae     .Lz1\@
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lz4\@
.Lz1\@:
    cmpq    \QREG, %rax
    jae     .Lzd\@
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .Lz1\@
.Lzd\@:
    /* accumulate X[i][:] += Y[i][k] * Z[k][:] for k = 0..r-1 */
    movq    %r12, %r15                  /* Z row pointer = Z */
    xorl    %ebp, %ebp                  /* k = 0 */
.Lk\@:
    cmpq    \RREG, %rbp
    jae     .Lkd\@
    vbroadcastsd (%r14,%rbp,8), %ymm0   /* Y[i][k] in all 4 lanes */
    xorl    %eax, %eax                  /* j = 0 */
.Lj4\@:
    cmpq    %r10, %rax
    jae     .Lj1\@
    vmovupd (%r15,%rax,8), %ymm1        /* Z[k][j..j+3] */
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r13,%rax,8), %ymm1, %ymm1 /* += X[i][j..j+3] */
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lj4\@
.Lj1\@:
    cmpq    \QREG, %rax
    jae     .Ljd\@
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lj1\@
.Ljd\@:
    leaq    (%r15,\QREG,8), %r15        /* next row of Z */
    incq    %rbp
    jmp     .Lk\@
.Lkd\@:
    leaq    (%r13,\QREG,8), %r13        /* next row of X */
    leaq    (%r14,\RREG,8), %r14        /* next row of Y */
    incq    %rbx
    cmpq    \PREG, %rbx
    jb      .Li\@
.endm

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* E = A * B :  p=ni(rdi), r=nk(rdx), q=nj(rsi) */
    MUL %rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp)

    /* F = C * D :  p=nj(rsi), r=nm(r8),  q=nl(rcx) */
    MUL %rsi, %r8,  %rcx, 72(%rsp), 80(%rsp), 88(%rsp)

    /* G = E * F :  p=ni(rdi), r=nj(rsi), q=nl(rcx) */
    MUL %rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp)

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
