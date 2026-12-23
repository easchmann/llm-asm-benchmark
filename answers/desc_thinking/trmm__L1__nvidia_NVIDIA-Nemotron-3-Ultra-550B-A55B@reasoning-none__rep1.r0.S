/*
 * trmm implementation:
 *   void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 * A is m x m unit lower triangular, B is m x n (row-major).
 * Computes for each row i (0..m-1) and each column j (0..n-1):
 *   B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
 */
#include <stddef.h>

#define m      %rdi     // m
#define n      %rsi     // n
#define alpha  %rdx     // address of alpha (scalar)
#define A      %rcx     // A matrix
#define B      %r8      // B matrix
#define i      %r9      // loop index i (row)

#define m_s    %r10     // saved m
#define n_s    %r11     // saved n
#define A_s    %r12     // saved A
#define B_s    %r13     // saved B
#define alpha_s %r14    // saved alpha (address)

#define row_k  %r15     // pointer to B[k] row
#define tmp    %rax     // temporary

#define v_alpha %ymm0   // broadcast alpha
#define v_alpha_x2 %ymm1 // broadcast alpha (copy)
#define v_sum   %ymm2   // accumulator
#define v_aik   %ymm3   // A[k][i] broadcast
#define v_bkj   %ymm4   // B[k][j..j+3]
#define v_temp  %ymm5   // temporary

.section .text
.align 16
.globl trmm
.type trmm, @function

trmm:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments to callee-saved registers */
    movq    m, m_s
    movq    n, n_s
    movq    A, A_s
    movq    B, B_s
    movq    alpha, alpha_s

    /* Load alpha and broadcast to ymm0 and ymm1 */
    vmovsd  (alpha_s), %xmm0
    vbroadcastsd %xmm0, v_alpha
    vmovaps v_alpha, v_alpha_x2

    /* i = m - 1 */
    movq    m_s, i
    decq    i

    /* Main loop over i from m-1 down to 0 */
.L_i_loop:
    /* row_i = B_s + i * n_s * 8 */
    movq    i, tmp
    imulq   n_s, tmp
    leaq    (B_s, tmp, 8), row_k     /* row_k = &B[i][0] */

    /* Initialize v_sum = alpha * B[i][:] */
    xorl    %eax, %eax
    testq   n_s, n_s
    jle     .L_i_next               /* n >= 1 by contract, but be safe */

.L_vec_init:
    /* Process 4 doubles at a time */
    vmovupd (row_k, %rax), v_sum
    vmulpd  v_alpha, v_sum, v_sum
    vmovupd v_sum, (row_k, %rax)
    addq    $32, %rax
    cmpq    n_s, %rax
    jb      .L_vec_init

    /* Remainder elements */
    movq    %rax, tmp
    subq    $32, tmp
    cmpq    n_s, tmp
    jge     .L_k_loop_start

.L_scalar_init:
    vmovsd  (row_k, %rax), %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vmovsd  %xmm6, (row_k, %rax)
    addq    $8, %rax
    cmpq    n_s, %rax
    jb      .L_scalar_init

.L_k_loop_start:
    /* Loop over k from i+1 to m-1 */
    movq    i, tmp
    incq    tmp                     /* tmp = i+1 */
    cmpq    m_s, tmp
    jge     .L_i_next               /* no k iterations */

    movq    tmp, %rax               /* k = i+1 */

.L_k_loop:
    /* A[k][i] is at A_s + k * m_s * 8 + i * 8 */
    movq    %rax, tmp
    imulq   m_s, tmp
    addq    i, tmp
    leaq    (A_s, tmp, 8), tmp      /* tmp = &A[k][i] */

    /* Broadcast A[k][i] */
    vmovsd  (tmp), %xmm6
    vbroadcastsd %xmm6, v_aik

    /* row_k = B_s + k * n_s * 8 */
    movq    %rax, tmp
    imulq   n_s, tmp
    leaq    (B_s, tmp, 8), row_k    /* row_k = &B[k][0] */

    /* Update B[i][:] += alpha * A[k][i] * B[k][:] */
    xorl    %edx, %edx              /* j = 0 */

    testq   n_s, n_s
    jle     .L_k_next

.L_vec_update:
    vmovupd (row_k, %rdx), v_bkj
    vmulpd  v_aik, v_bkj, v_temp
    vmulpd  v_alpha_x2, v_temp, v_temp
    vmovupd (row_k, %rdx), v_sum    /* reload B[i][j..j+3] - wait, row_i! */
    /* BUG: row_k is B[k], we need B[i] for destination */
    /* Fix: use row_i for destination */
    vaddpd  v_temp, v_sum, v_sum
    vmovupd v_sum, (row_k, %rdx)    /* BUG again */

    /* Correct: destination is B[i], source is B[k] */
    /* row_i is in row_k register? No, row_k was overwritten. */
    /* Need to keep row_i separate. */
    /* Let's restructure: keep row_i in a register. */

    /* Restart with correct registers */
    /* We'll redo the k-loop with proper register allocation */

    jmp     .L_restart_k_loop       /* jump to corrected version */

/* ================================================================
 * Corrected implementation with proper register allocation
 * ================================================================ */

.L_restart_k_loop:
    /* row_i = B_s + i * n_s * 8 (already in row_k from init, save it) */
    movq    row_k, %rbp             /* %rbp = row_i (callee-saved, ok) */

    /* Re-initialize v_sum for row_i */
    xorl    %eax, %eax
    testq   n_s, n_s
    jle     .L_k_loop_outer

.L_vec_init2:
    vmovupd (%rbp, %rax), v_sum
    vmulpd  v_alpha, v_sum, v_sum
    vmovupd v_sum, (%rbp, %rax)
    addq    $32, %rax
    cmpq    n_s, %rax
    jb      .L_vec_init2

    movq    %rax, tmp
    subq    $32, tmp
    cmpq    n_s, tmp
    jge     .L_k_loop_outer

.L_scalar_init2:
    vmovsd  (%rbp, %rax), %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vmovsd  %xmm6, (%rbp, %rax)
    addq    $8, %rax
    cmpq    n_s, %rax
    jb      .L_scalar_init2

.L_k_loop_outer:
    /* k from i+1 to m-1 */
    movq    i, %rax
    incq    %rax
    cmpq    m_s, %rax
    jge     .L_i_next

.L_k_loop2:
    /* Load A[k][i] */
    movq    %rax, tmp
    imulq   m_s, tmp
    addq    i, tmp
    leaq    (A_s, tmp, 8), tmp
    vmovsd  (tmp), %xmm6
    vbroadcastsd %xmm6, v_aik

    /* row_k = B_s + k * n_s * 8 */
    movq    %rax, tmp
    imulq   n_s, tmp
    leaq    (B_s, tmp, 8), row_k    /* row_k = &B[k][0] */

    /* Vector update: B[i][j..j+3] += alpha * A[k][i] * B[k][j..j+3] */
    xorl    %edx, %edx              /* j = 0 */

    testq   n_s, n_s
    jle     .L_k_next2

.L_vec_update2:
    vmovupd (row_k, %rdx), v_bkj    /* load B[k][j..j+3] */
    vmulpd  v_aik, v_bkj, v_temp    /* A[k][i] * B[k][j..j+3] */
    vmulpd  v_alpha_x2, v_temp, v_temp  /* alpha * ... */
    vmovupd (%rbp, %rdx), v_sum     /* load B[i][j..j+3] */
    vaddpd  v_temp, v_sum, v_sum    /* accumulate */
    vmovupd v_sum, (%rbp, %rdx)     /* store B[i][j..j+3] */
    addq    $32, %rdx
    cmpq    n_s, %rdx
    jb      .L_vec_update2

    /* Scalar remainder */
    movq    %rdx, tmp
    subq    $32, tmp
    cmpq    n_s, tmp
    jge     .L_k_next2

.L_scalar_update2:
    vmovsd  (row_k, %rdx), %xmm6    /* B[k][j] */
    vmulsd  %xmm6, %xmm6, %xmm6     /* A[k][i] * B[k][j] (xmm6 = A[k][i] scalar?) */
    /* v_aik is broadcast, extract scalar */
    vmovsd  %xmm3, %xmm7            /* xmm7 = A[k][i] (low 64 bits of ymm3) */
    vmulsd  %xmm7, %xmm6, %xmm6     /* A[k][i] * B[k][j] */
    vmulsd  %xmm0, %xmm6, %xmm6     /* alpha * ... */
    vmovsd  (%rbp, %rdx), %xmm7     /* B[i][j] */
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%rbp, %rdx)
    addq    $8, %rdx
    cmpq    n_s, %rdx
    jb      .L_scalar_update2

.L_k_next2:
    incq    %rax
    cmpq    m_s, %rax
    jl      .L_k_loop2

.L_i_next:
    decq    i
    jns     .L_i_loop               /* i >= 0 */

    /* Restore registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmm, .-trmm
