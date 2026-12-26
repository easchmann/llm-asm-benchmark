/*
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
 * Only update j <= i (lower triangle including diagonal).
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

    leaq    0(,%rdi,8), %r11    /* r11 = n * 8  (C row stride in bytes) */
    leaq    0(,%rsi,8), %r10    /* r10 = m * 8  (A row stride in bytes) */

    movsd   %xmm0, %xmm8        /* xmm8 = alpha */
    movsd   %xmm1, %xmm9        /* xmm9 = beta */

    /* For each row i: */
    xorq    %rbx, %rbx          /* rbx = i = 0 */

.L_outer_i:
    cmpq    %r15, %rbx
    jge     .L_done

    /* Compute &A[i][0] and &C[i][0] for this row i */
    movq    %rbx, %rax
    imulq   %r10, %rax
    addq    %r12, %rax
    movq    %rax, %r8           /* r8 = &A[i][0] (fixed for row i) */

    movq    %rbx, %rax
    imulq   %r11, %rax
    addq    %r13, %rax
    movq    %rax, %r9           /* r9 = &C[i][0] (fixed for row i) */

    /* For each col j=0..i: */
    xorq    %rbp, %rbp          /* rbp = j = 0 */

.L_inner_j:
    cmpq    %rbx, %rbp
    jg      .L_next_i

    /* Compute &A[j][0] = A_base + j * (m*8) */
    movq    %rbp, %rdi
    imulq   %r10, %rdi
    addq    %r12, %rdi          /* rdi = &A[j][0] for this (i,j) */

    /* Compute &C[i][j] = C_row + j*8 = r9 + rbp*8 */
    leaq    (%r9,%rbp,8), %rcx  /* rcx = &C[i][j] */

    /* Compute dot = sum_{k=0}^{m-1} A[i][k] * A[j][k] */
    /* r8 = &A[i][0]  (advance via offset) */
    /* rdi = &A[j][0] (advance via offset) */
    /* r14 = m */
    /* Use the dot product in xmm2 (scalar accumulators xmm2..xmm4 or AVX ymm) */

    /* We'll use ymm2 and ymm3 as two AVX accumulators. */
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %r14, %rsi          /* rsi = remaining count */
    xorq    %rdx, %rdx          /* rdx = byte offset (for pointer arithmetic) */

    /* 8-double (ymm) main loop */
.L_dot_vec:
    cmpq    $8, %rsi
    jl      .L_dot_scalar

    vmovupd (%r8,%rdx),         %ymm4
    vmovupd 32(%r8,%rdx),       %ymm5
    vmovupd (%rdi,%rdx),        %ymm6
    vmovupd 32(%rdi,%rdx),      %ymm7

    vmulpd  %ymm6, %ymm4, %ymm4
    vmulpd  %ymm7, %ymm5, %ymm5

    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $64, %rdx
    subq    $8, %rsi
    jmp     .L_dot_vec

.L_dot_scalar:
    /* Reduce ymm2 and ymm3 down to a single scalar in xmm2 */
    vaddpd  %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    /* Process remaining < 8 elements one at a time */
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
    vmovsd  (%rcx), %xmm3       /* C[i][j] */
    vmulsd  %xmm9, %xmm3, %xmm3 /* beta * C[i][j] */
    vmulsd  %xmm8, %xmm2, %xmm2 /* alpha * dot */
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx)       /* store back */

    incq    %rbp                /* j++ */
    jmp     .L_inner_j

.L_next_i:
    incq    %rbx                /* i++ */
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
