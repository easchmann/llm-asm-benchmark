/*
 * trmm implementation:
 *   void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 * A is m x m unit lower triangular, B is m x n (row-major).
 * Computes for each row i (0..m-1) and each column j (0..n-1):
 *   B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
 *
 * System V AMD64 ABI:
 *   RDI = m, RSI = n, RDX = alpha (by value, in xmm0), RCX = A, R8 = B
 */

#include <stddef.h>

/* General purpose register aliases */
#define M       %rdi
#define N       %rsi
#define A_PTR   %rcx
#define B_PTR   %r8

#define M_S     %r10
#define N_S     %r11
#define A_S     %r12
#define B_S     %r13
#define I_IDX   %r9
#define K_IDX   %rax
#define TMP_IDX %rdx
#define ROW_I   %rbp    /* callee-saved, preserved across calls (none here) */
#define ROW_K   %r14    /* callee-saved */
#define ALPHA_S %r15    /* callee-saved: holds alpha scalar address (or we keep alpha in xmm) */

/* Vector register aliases */
#define V_ALPHA   %ymm0
#define V_AIK     %ymm1
#define V_BKJ     %ymm2
#define V_TEMP    %ymm3
#define V_SUM     %ymm4

.section .text
.align 16
.globl trmm
.type trmm, @function

trmm:
    /* Prologue: save callee-saved registers we will use */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments to callee-saved registers */
    movq    M, M_S
    movq    N, N_S
    movq    A_PTR, A_S
    movq    B_PTR, B_S

    /* Alpha is passed in xmm0 (lower 64 bits of ymm0).
     * Broadcast to full ymm0 for vector use. Keep a copy in ymm5? We only have ymm0-ymm4 defined.
     * We'll keep alpha in xmm0 for scalar, and broadcast to ymm0 for vector.
     * But we need ymm0 for V_ALPHA. So broadcast xmm0 -> ymm0.
     */
    vbroadcastsd %xmm0, V_ALPHA   /* V_ALPHA = [alpha, alpha, alpha, alpha] */

    /* i = m - 1 */
    movq    M_S, I_IDX
    decq    I_IDX
    jmp     .L_i_loop_test        /* handle m=0? but m>=1 per contract */

.align 16
.L_i_loop:
    /* ROW_I = B_S + I_IDX * N_S * 8 */
    movq    I_IDX, TMP_IDX
    imulq   N_S, TMP_IDX
    leaq    (B_S, TMP_IDX, 8), ROW_I

    /* Initialize B[i][:] = alpha * B[i][:] */
    xorl    %eax, %eax            /* j = 0 (byte offset) */
    testq   N_S, N_S
    jle     .L_k_loop_start       /* n >= 1, but be safe */

.align 16
.L_vec_init:
    vmovupd (ROW_I, %rax), V_SUM
    vmulpd  V_ALPHA, V_SUM, V_SUM
    vmovupd V_SUM, (ROW_I, %rax)
    addq    $32, %rax
    cmpq    N_S, %rax
    jb      .L_vec_init

    /* Remainder loop for n not multiple of 4 */
    movq    %rax, TMP_IDX
    subq    $32, TMP_IDX
    cmpq    N_S, TMP_IDX
    jge     .L_k_loop_start

.align 16
.L_scalar_init:
    vmovsd  (ROW_I, %rax), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (ROW_I, %rax)
    addq    $8, %rax
    cmpq    N_S, %rax
    jb      .L_scalar_init

.align 16
.L_k_loop_start:
    /* k from i+1 to m-1 */
    movq    I_IDX, K_IDX
    incq    K_IDX
    cmpq    M_S, K_IDX
    jge     .L_i_next

.align 16
.L_k_loop:
    /* Load A[k][i] : address = A_S + (K_IDX * M_S + I_IDX) * 8 */
    movq    K_IDX, TMP_IDX
    imulq   M_S, TMP_IDX
    addq    I_IDX, TMP_IDX
    leaq    (A_S, TMP_IDX, 8), TMP_IDX
    vmovsd  (TMP_IDX), %xmm1
    vbroadcastsd %xmm1, V_AIK    /* V_AIK = [A[k][i], ...] */

    /* ROW_K = B_S + K_IDX * N_S * 8 */
    movq    K_IDX, TMP_IDX
    imulq   N_S, TMP_IDX
    leaq    (B_S, TMP_IDX, 8), ROW_K

    /* Vector update: B[i][j:j+3] += alpha * A[k][i] * B[k][j:j+3] */
    xorl    %edx, %edx            /* j byte offset = 0 */
    testq   N_S, N_S
    jle     .L_k_next

.align 16
.L_vec_update:
    vmovupd (ROW_K, %rdx), V_BKJ         /* load B[k][j..j+3] */
    vmulpd  V_AIK, V_BKJ, V_TEMP         /* A[k][i] * B[k][j..j+3] */
    vmulpd  V_ALPHA, V_TEMP, V_TEMP      /* alpha * ... */
    vmovupd (ROW_I, %rdx), V_SUM         /* load B[i][j..j+3] */
    vaddpd  V_TEMP, V_SUM, V_SUM         /* accumulate */
    vmovupd V_SUM, (ROW_I, %rdx)         /* store B[i][j..j+3] */
    addq    $32, %rdx
    cmpq    N_S, %rdx
    jb      .L_vec_update

    /* Scalar remainder */
    movq    %rdx, TMP_IDX
    subq    $32, TMP_IDX
    cmpq    N_S, TMP_IDX
    jge     .L_k_next

.align 16
.L_scalar_update:
    vmovsd  (ROW_K, %rdx), %xmm1         /* B[k][j] */
    vmulsd  %xmm1, %xmm1, %xmm1          /* square? No, need A[k][i] scalar */
    /* V_AIK low 64 bits is A[k][i]. Extract to xmm2. */
    vmovsd  %xmm1, %xmm2                 /* dummy, will fix */
    /* Better: keep A[k][i] in a scalar register. We have it in %xmm1 before broadcast. */
    /* But %xmm1 is overwritten. Let's save A[k][i] in %xmm5 (caller-saved, ok). */
    /* Actually, we can just reload from memory or keep in xmm register.
     * We have %xmm0 = alpha. Use %xmm5 for A[k][i] scalar. */
    vmovsd  (TMP_IDX), %xmm5             /* reload A[k][i] (TMP_IDX still holds &A[k][i]? No, TMP_IDX reused). */
    /* TMP_IDX was overwritten in remainder setup. Recompute or save earlier.
     * Simpler: after loading A[k][i] into %xmm1, save to %xmm5 before broadcast. */
    /* We'll adjust: in .L_k_loop, after vmovsd (TMP_IDX), %xmm1, do vmovsd %xmm1, %xmm5. */
    /* But we are already in .L_scalar_update. Let's restructure: save A[k][i] scalar in %xmm5 at top of k-loop. */
    /* For now, recompute address: */
    movq    K_IDX, TMP_IDX
    imulq   M_S, TMP_IDX
    addq    I_IDX, TMP_IDX
    leaq    (A_S, TMP_IDX, 8), TMP_IDX
    vmovsd  (TMP_IDX), %xmm5             /* A[k][i] */

    vmovsd  (ROW_K, %rdx), %xmm1         /* B[k][j] */
    vmulsd  %xmm5, %xmm1, %xmm1          /* A[k][i] * B[k][j] */
    vmulsd  %xmm0, %xmm1, %xmm1          /* alpha * ... */
    vmovsd  (ROW_I, %rdx), %xmm2         /* B[i][j] */
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (ROW_I, %rdx)
    addq    $8, %rdx
    cmpq    N_S, %rdx
    jb      .L_scalar_update

.align 16
.L_k_next:
    incq    K_IDX
    cmpq    M_S, K_IDX
    jl      .L_k_loop

.align 16
.L_i_next:
    decq    I_IDX
    jns     .L_i_loop

/* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmm, .-trmm

