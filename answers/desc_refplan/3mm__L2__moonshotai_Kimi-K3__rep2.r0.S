/* mm3: G = (A*B) * (C*D)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * On entry: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E,
 *           A, B, F, C, D, G on the stack.
 * After pushing 6 callee-saved registers (48 bytes):
 *           A=56(%rsp), B=64(%rsp), F=72(%rsp),
 *           C=80(%rsp), D=88(%rsp), G=96(%rsp).
 *
 * Register use inside each product X(p x q) = Y(p x r) * Z(r x q):
 *   rbx = i (row index)
 *   r13 = &X[i][0]        (advances by 8*q per row)
 *   r14 = &Y[i][0]        (advances by 8*r per row)
 *   rbp = k (inner index)
 *   r15 = &Z[k][0]        (reset to Z each row, advances by 8*q)
 *   r12 = Z base
 *   rax = j (column index)
 *   r10 = q & -4
 *   ymm0 = broadcast of Y[i][k], ymm1 = temporary
 */

    .text

.macro MATMUL preg, rreg, qreg, X, Y, Z
    movq    \X, %r13
    movq    \Y, %r14
    movq    \Z, %r12
    movq    \qreg, %r10
    andq    $-4, %r10               /* q rounded down to multiple of 4 */
    xorl    %ebx, %ebx              /* i = 0 */
1:                                  /* row loop */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax              /* j = 0 */
2:                                  /* zero X[i][j], vector part */
    cmpq    %r10, %rax
    jge     3f
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     2b
3:                                  /* zero X[i][j], scalar tail */
    cmpq    \qreg, %rax
    jge     4f
    vmovsd  %xmm0, (%r13,%rax,8)
    addq    $1, %rax
    jmp     3b
4:                                  /* accumulate over k */
    xorl    %ebp, %ebp              /* k = 0 */
    movq    %r12, %r15              /* r15 = &Z[0][0] */
5:                                  /* k loop */
    cmpq    \rreg, %rbp
    jge     8f
    vbroadcastsd (%r14,%rbp,8), %ymm0   /* ymm0 = Y[i][k] in all lanes */
    xorl    %eax, %eax              /* j = 0 */
6:                                  /* X[i][j] += Y[i][k]*Z[k][j], vector */
    cmpq    %r10, %rax
    jge     7f
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r13,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     6b
7:                                  /* scalar tail */
    cmpq    \qreg, %rax
    jge     77f
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    addq    $1, %rax
    jmp     7b
77:
    addq    $1, %rbp                /* k++ */
    leaq    (%r15,\qreg,8), %r15    /* next row of Z */
    jmp     5b
8:
    addq    $1, %rbx                /* i++ */
    leaq    (%r13,\qreg,8), %r13    /* next row of X */
    leaq    (%r14,\rreg,8), %r14    /* next row of Y */
    cmpq    \preg, %rbx
    jl      1b
.endm

    .p2align 4
    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* E = A * B : p = ni (rdi), r = nk (rdx), q = nj (rsi) */
    MATMUL  %rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp)

    /* F = C * D : p = nj (rsi), r = nm (r8), q = nl (rcx) */
    MATMUL  %rsi, %r8, %rcx, 72(%rsp), 80(%rsp), 88(%rsp)

    /* G = E * F : p = ni (rdi), r = nj (rsi), q = nl (rcx) */
    MATMUL  %rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp)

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
