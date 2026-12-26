    .text
    .globl bicg
    .type bicg, @function

bicg:
    movq    8(%rsp), %r10
    movq    %rdi, %r12        /* m */
    movq    %rsi, %r13        /* n */
    movq    %rdx, %r14        /* A */
    movq    %rcx, %r15        /* s */
    movq    %r8,  %r11        /* q */
    movq    %r9,  %rbx        /* p */

    /* Clear s[0..m-1] */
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
    xorq    %rax, %rax
    testq   %r13, %r13
    jle     .Ldone

.Louter_loop:
    /* r[i] */
    movsd   0(%r10, %rax, 8), %xmm1

    /* A_row = A + i*m*8 */
    movq    %rax, %rdi
    imulq   %r12, %rdi
    leaq    0(%r14, %rdi, 8), %rdi

    /* q[i] accumulator */
    xorps   %xmm2, %xmm2

    /* Inner loop: j = 0 to m-1 */
    xorq    %rcx, %rcx
    testq   %r12, %r12
    jle     .Linner_done

.Linner_loop:
    /* A[i][j] */
    movsd   0(%rdi, %rcx, 8), %xmm3    /* xmm3 = A_ij */
    /* p[j] */
    movsd   0(%rbx, %rcx, 8), %xmm4    /* xmm4 = p_j */

    /* q[i] += A_ij * p_j */
    mulsd   %xmm4, %xmm3                /* xmm3 = A*p */
    addsd   %xmm3, %xmm2                /* xmm2 += A*p */

    /* s[j] += r[i] * A_ij  -- but xmm3 is now A*p, need original A */
    /* Reload A or compute differently */
    movsd   0(%rdi, %rcx, 8), %xmm5    /* xmm5 = A_ij (reload) */
    mulsd   %xmm1, %xmm5                /* xmm5 = r_i * A_ij */
    /* s[j] += xmm5 */
    movsd   0(%r15, %rcx, 8), %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, 0(%r15, %rcx, 8)

    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Linner_loop

.Linner_done:
    movsd   %xmm2, 0(%r11, %rax, 8)
    incq    %rax
    cmpq    %r13, %rax
    jl      .Louter_loop

.Ldone:
    ret
    .size bicg, .-bicg
