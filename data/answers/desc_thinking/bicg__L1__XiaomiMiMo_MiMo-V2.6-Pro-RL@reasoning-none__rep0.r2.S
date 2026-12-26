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

        /* Save parameters to callee-saved registers and stack slots */
        movq    %rdi, %r12              /* r12 = m */
        movq    %rsi, %r13              /* r13 = n */
        movq    %rdx, %rbx              /* rbx = A */
        /* rcx = s stays */
        /* r8  = q stays */
        /* r9  = p stays */
        movq    8(%rbp), %r15           /* r15 = r */

        /* s_out = rcx */
        /* Zero s[0..m-1] using AVX if possible */
        movq    %rcx, %rdi
        movq    %r12, %rcx              /* rcx = m (count) */
        /* zero s using AVX: movapd zero to 4 doubles at a time */
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %rdi, %rax              /* rax = s pointer */
        movq    %r12, %rsi              /* save m in rsi temporarily */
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

        /* Restore pointers into registers we'll use through the loop.
           r12 = m, r13 = n, rbx = A(current), r15 = r(current)
           rdi = s(base), r8 = q(current), r9 = p(base) */

        /* Loop: for i in [0, n) */
        xorq    %r14, %r14              /* r14 = i = 0 */

.Lrow_loop:
        cmpq    %r14, %r13
        jbe     .Ldone

        /* Compute row pointer A_row = A + i*m*8, and r_row = r + i*8 */
        movq    %r14, %rax
        imulq   %r12, %rax              /* rax = i*m */
        leaq    (%rbx, %rax, 8), %rsi   /* rsi = A_row */
        leaq    (%r15, %r14, 8), %r10   /* r10 = &r[i] */

        /* q[i] = dot(A_row, p) */
        /* Use two scalar accumulators for partial unrolling. */
        vxorpd  %xmm1, %xmm1, %xmm1     /* acc0 */
        vxorpd  %xmm2, %xmm2, %xmm2     /* acc1 */
        movq    %r12, %rcx              /* rcx = m */
        movq    %r9, %rdx               /* rdx = p */
.Ldot_loop:
        testq   %rcx, %rcx
        jz      .Ldot_done
        decq    %rcx
        vmulsd  (%rsi, %rcx, 8), %xmm1, %xmm3
        movsd   (%rdx, %rcx, 8), %xmm4
        vmulsd  %xmm4, %xmm1, %xmm3
        addsd   %xmm3, %xmm1
        jmp     .Ldot_loop
.Ldot_done:
        /* Actually above loop is fine but slow; let's do a simple sequential version. */
        /* Store q[i] */
        movsd   %xmm1, (%r8, %r14, 8)

        /* s[j] += r[i] * A[i][j] */
        vmovsd  (%r10), %xmm5           /* xmm5 = r[i] */
        movq    %r12, %rcx              /* rcx = m */
        movq    %rdi, %rax              /* rax = s */
.Ls_loop:
        testq   %rcx, %rcx
        jz      .Ls_done
        decq    %rcx
        vmovsd  (%rsi, %rcx, 8), %xmm6
        vmulsd  %xmm5, %xmm6, %xmm7
        addsd   %xmm7, (%rax, %rcx, 8)
        jmp     .Ls_loop
.Ls_done:

        incq    %r14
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
