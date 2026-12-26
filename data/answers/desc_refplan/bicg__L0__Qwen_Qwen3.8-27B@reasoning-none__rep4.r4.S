    .text
    .globl bicg
    .type bicg, @function
    .size bicg, .-bicg

bicg:
    /*
     * void bicg(long m, long n, const double *A, double *s, double *q,
     *           const double *p, const double *r)
     *
     * System V calling convention (x86-64 Linux):
     *   %rdi = m
     *   %rsi = n
     *   %rdx = A
     *   %rcx = s
     *   %r8  = q
     *   %r9  = p
     *   8(%rsp) = r
     */

    /* r is in 8(%rsp) before we do anything */
    movq    8(%rsp), %r10

    /* Preserve arguments in callee-saved registers */
    movq    %rdi, %r12        /* m */
    movq    %rsi, %r13        /* n */
    movq    %rdx, %r14        /* A */
    movq    %rcx, %r15        /* s */
    movq    %r8,  %rbx        /* q */
    movq    %r9,  %r11        /* p */

    /* ---------- Clear s[0..m-1] to zero ---------- */
    testq   %r12, %r12
    jle     .Lafter_clear_s
    xorps   %xmm0, %xmm0
    xorq    %rax, %rax
.Lclear_s:
    movsd   %xmm0, 0(%r15, %rax, 8)
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lclear_s
.Lafter_clear_s:

    /* ---------- Outer loop over rows i = 0..n-1 ---------- */
    xorq    %rax, %rax        /* i = 0 */
    testq   %r13, %r13
    jle     .Ldone

.Louter_loop:
    /* Load r[i] into xmm1 */
    movsd   0(%r10, %rax, 8), %xmm1

    /* A_row = A + i*m doubles */
    movq    %rax, %rdi
    imulq   %r12, %rdi
    leaq    0(%r14, %rdi, 8), %rdi    /* %rdi = &A[i][0] */

    /* Accumulator for q[i] */
    xorps   %xmm2, %xmm2

    /* Inner loop: j = 0..m-1 */
    xorq    %rcx, %rcx        /* j = 0 */
    testq   %r12, %r12
    jle     .Linner_done

.Linner_loop:
    /* Load A[i][j] into xmm3 (we'll need it twice, keep a copy) */
    movsd   0(%rdi, %rcx, 8), %xmm3
    movsd   %xmm3, %xmm5      /* xmm5 = A_ij (copy) */

    /* Load p[j] into xmm4 */
    movsd   0(%r11, %rcx, 8), %xmm4

    /* q[i] += A_ij * p[j] */
    mulsd   %xmm4, %xmm3      /* xmm3 = A_ij * p_j */
    addsd   %xmm3, %xmm2      /* xmm2 += A_ij * p_j */

    /* s[j] += r[i] * A_ij */
    mulsd   %xmm1, %xmm5      /* xmm5 = r[i] * A_ij */
    movsd   0(%r15, %rcx, 8), %xmm6
    addsd   %xmm5, %xmm6      /* xmm6 += r[i] * A_ij */
    movsd   %xmm6, 0(%r15, %rcx, 8)

    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Linner_loop

.Linner_done:
    /* Store q[i] */
    movsd   %xmm2, 0(%rbx, %rax, 8)

    incq    %rax
    cmpq    %r13, %rax
    jl      .Louter_loop

.Ldone:
    ret

    .section .note.GNU-stack,"",@progbits
