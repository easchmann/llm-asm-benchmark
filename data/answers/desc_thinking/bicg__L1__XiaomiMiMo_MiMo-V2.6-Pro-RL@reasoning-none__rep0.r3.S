/*
 * bicg - Bi-Conjugate Gradient step
 *
 * void bicg(long m, long n, const double *A,
 *           double *s, double *q, const double *p, const double *r);
 *
 * A is an n x m row-major matrix (A[i][j] == A[i*m + j]).
 * s, p have m elements; q, r have n elements.
 * s and q are outputs (initial contents undefined).
 *
 * Semantics:
 *   for j in [0, m): s[j] = 0
 *   for i in [0, n):
 *       q[i] = sum_j A[i][j] * p[j]
 *       for j in [0, m): s[j] += r[i] * A[i][j]
 *
 * System V AMD64 calling convention:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
 *   8(%rsp) on entry = r
 */

        .text
        .globl  bicg
        .type   bicg, @function

bicg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Save parameters to callee-saved registers */
        movq    %rdi, %r12              /* r12 = m */
        movq    %rsi, %r13              /* r13 = n */
        movq    %rdx, %rbx              /* rbx = A */
        /* rcx = s stays */
        movq    %r8,  %r8               /* r8  = q */
        movq    %r9,  %r9               /* r9  = p */
        movq    8(%rbp), %r15           /* r15 = r */

        /* Zero s[0..m-1] */
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %rcx, %r14              /* r14 = s pointer (base) */
        movq    %r12, %rsi              /* rsi = m remaining */
        movq    %r14, %rax              /* rax = s cursor */
.Lzero_vec:
        cmpq    $4, %rsi
        jb      .Lzero_scalar
        vmovapd %xmm0, (%rax)
        addq    $32, %rax
        subq    $4, %rsi
        jmp     .Lzero_vec
.Lzero_scalar:
        testq   %rsi, %rsi
        jz      .Lzero_done
.Lzero_scalar_loop:
        movsd   %xmm0, (%rax)
        addq    $8, %rax
        decq    %rsi
        jnz     .Lzero_scalar_loop
.Lzero_done:

        /* r12 = m, r13 = n, rbx = A(base), r14 = s(base),
           r8 = q(base), r9 = p(base), r15 = r(base) */

        xorq    %r10, %r10              /* r10 = i = 0 */

.Lrow_loop:
        cmpq    %r10, %r13
        jbe     .Ldone

        /* Compute row pointer A_row = A + i*m*8, and &r[i] */
        movq    %r10, %rax
        imulq   %r12, %rax              /* rax = i*m */
        leaq    (%rbx, %rax, 8), %rsi   /* rsi = A_row */
        leaq    (%r15, %r10, 8), %rdx   /* rdx = &r[i] */

        /* q[i] = dot(A_row, p) */
        vxorpd  %xmm1, %xmm1, %xmm1
        movq    %r12, %rcx              /* rcx = m */
        movq    %r9,  %rax              /* rax = p */
.Ldot_loop:
        testq   %rcx, %rcx
        jz      .Ldot_done
        decq    %rcx
        vmovsd  (%rsi, %rcx, 8), %xmm2
        vmulsd  (%rax, %rcx, 8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        jmp     .Ldot_loop
.Ldot_done:
        vmovsd  %xmm1, (%r8, %r10, 8)   /* q[i] = xmm1 */

        /* s[j] += r[i] * A[i][j] */
        vmovsd  (%rdx), %xmm3           /* xmm3 = r[i] */
        movq    %r12, %rcx              /* rcx = m */
        movq    %r14, %rax              /* rax = s */
.Ls_loop:
        testq   %rcx, %rcx
        jz      .Ls_done
        decq    %rcx
        vmovsd  (%rsi, %rcx, 8), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vaddsd  %xmm4, (%rax, %rcx, 8), %xmm4
        vmovsd  %xmm4, (%rax, %rcx, 8)
        jmp     .Ls_loop
.Ls_done:

        incq    %r10
        jmp     .Lrow_loop

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        movq    %rbp, %rsp
        popq    %rbp
        ret

        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
