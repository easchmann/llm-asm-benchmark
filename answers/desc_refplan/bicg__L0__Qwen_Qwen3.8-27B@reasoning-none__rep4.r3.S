    .text
    .globl bicg
    .type bicg, @function

bicg:
    /*
     * void bicg(long m, long n, const double *A, double *s, double *q,
     *           const double *p, const double *r)
     *
     * System V calling convention:
     *   %rdi = m
     *   %rsi = n
     *   %rdx = A
     *   %rcx = s
     *   %r8  = q
     *   %r9  = p
     *   8(%rsp) = r
     */

    /* Save callee-saved registers that we will use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp          /* align stack and space for r */

    /* Load r pointer (7th arg) into the space we just made */
    movq    8+16(%rsp), %r10   /* r */

    /* Move arguments into convenient registers (using r12-r15, rbx) */
    movq    %rdi, %r12         /* m */
    movq    %rsi, %r13         /* n */
    movq    %rdx, %r14         /* A */
    movq    %rcx, %r15         /* s */
    movq    %r8,  %rbx         /* q */
    movq    %r9,  %r11         /* p */

    /* Clear s[0..m-1] to zero */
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

    /* Outer loop: i = 0 to n-1 */
    xorq    %rax, %rax         /* row index i */
    testq   %r13, %r13
    jle     .Ldone

.Louter_loop:
    /* Load r[i] */
    movsd   0(%r10, %rax, 8), %xmm1   /* xmm1 = r[i] */

    /* Compute A_row pointer: A + i*m*8 */
    movq    %rax, %rdi
    imulq   %r12, %rdi
    leaq    0(%r14, %rdi, 8), %rdi    /* %rdi = &A[i][0] */

    /* Initialize q[i] accumulator */
    xorps   %xmm2, %xmm2              /* xmm2 = 0.0 */

    /* Inner loop: j = 0 to m-1 */
    xorq    %rcx, %rcx                /* column index j */
    testq   %r12, %r12
    jle     .Linner_done

.Linner_loop:
    /* Load A[i][j] */
    movsd   0(%rdi, %rcx, 8), %xmm3   /* xmm3 = A_ij */
    /* Load p[j] */
    movsd   0(%r11, %rcx, 8), %xmm4   /* xmm4 = p_j */

    /* q[i] += A_ij * p_j */
    mulsd   %xmm4, %xmm3              /* xmm3 = A_ij * p_j */
    addsd   %xmm3, %xmm2              /* xmm2 += A_ij * p_j */

    /* s[j] += r[i] * A_ij */
    /* Need original A_ij, reload it */
    movsd   0(%rdi, %rcx, 8), %xmm5   /* xmm5 = A_ij */
    mulsd   %xmm1, %xmm5              /* xmm5 = r[i] * A_ij */
    /* Add to s[j] */
    movsd   0(%r15, %rcx, 8), %xmm6   /* xmm6 = s[j] */
    addsd   %xmm5, %xmm6              /* xmm6 += r[i] * A_ij */
    movsd   %xmm6, 0(%r15, %rcx, 8)   /* s[j] = xmm6 */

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
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size bicg, .-bicg
