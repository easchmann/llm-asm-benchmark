/*
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * C is n x n, A is n x m, both stored row-major.
 * Updates only lower triangle of C (j <= i):
 *   C[i][j] = beta * C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k]
 *
 * System V AMD64 ABI:
 *   n     = %rdi
 *   m     = %rsi
 *   alpha = %xmm0
 *   beta  = %xmm1
 *   C     = %r8
 *   A     = %r9
 */

.globl syrk
.text
.p2align 4
syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          /* r15 = n */
    movq    %rsi, %r14          /* r14 = m */
    movq    %r8,  %r13          /* r13 = C base */
    movq    %r9,  %r12          /* r12 = A base */

    leaq    0(,%r14,8), %r11    /* r11 = A row stride = m*8 */
    leaq    0(,%r15,8), %r10    /* r10 = C row stride = n*8 */

    movsd   %xmm0, %xmm8        /* xmm8 = alpha */
    movsd   %xmm1, %xmm9        /* xmm9 = beta */

    xorq    %rbx, %rbx          /* rbx = i = 0 */

.L_outer_i:
    cmpq    %r15, %rbx
    jge     .L_done

    /* r8 = &A[i][0] */
    movq    %rbx, %rax
    imulq   %r11, %rax
    addq    %r12, %rax
    movq    %rax, %r8

    /* r9 = &C[i][0] */
    movq    %rbx, %rax
    imulq   %r10, %rax
    addq    %r13, %rax
    movq    %rax, %r9

    xorq    %rbp, %rbp          /* rbp = j = 0 */

.L_inner_j:
    cmpq    %rbx, %rbp
    jg      .L_next_i

    /* rdi = &A[j][0] */
    movq    %rbp, %rax
    imulq   %r11, %rax
    addq    %r12, %rax
    movq    %rax, %rdi

    /* rcx = &C[i][j] */
    leaq    (%r9,%rbp,8), %rcx

    /* dot product: sum_k A[i][k]*A[j][k] */
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %r14, %rsi
    xorq    %rdx, %rdx

.L_dot_vec:
    cmpq    $8, %rsi
    jl      .L_dot_vec_done

    vmovupd (%r8,%rdx),       %ymm4
    vmovupd 32(%r8,%rdx),     %ymm5
    vmovupd (%rdi,%rdx),      %ymm6
    vmovupd 32(%rdi,%rdx),    %ymm7

    vmulpd  %ymm6, %ymm4, %ymm4
    vmulpd  %ymm7, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $64, %rdx
    subq    $8, %rsi
    jmp     .L_dot_vec

.L_dot_vec_done:
    vaddpd  %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.L_dot_scalar_loop:
    testq   %rsi, %rsi
    jz      .L_dot_done

    vmovsd  (%r8,%rdx),     %xmm3
    vmovsd  (%rdi,%rdx),    %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    addq    $8, %rdx
    decq    %rsi
    jmp     .L_dot_scalar_loop

.L_dot_done:
    /* C[i][j] = beta * C[i][j] + alpha * dot */
    vmovsd  (%rcx), %xmm3
    vmulsd  %xmm9, %xmm3, %xmm3
    vmulsd  %xmm8, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx)

    incq    %rbp
    jmp     .L_inner_j

.L_next_i:
    incq    %rbx
    jmp     .L_outer_i

.L_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
