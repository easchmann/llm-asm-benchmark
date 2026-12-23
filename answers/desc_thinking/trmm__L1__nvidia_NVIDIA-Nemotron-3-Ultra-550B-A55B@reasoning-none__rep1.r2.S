/*
 * trmm implementation:
 *   void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 * A is m x m unit lower triangular, B is m x n (row-major).
 * Computes for each row i (0..m-1) and each column j (0..n-1):
 *   B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
 *
 * System V AMD64 ABI:
 *   RDI = m, RSI = n, RDX = alpha (in xmm0), RCX = A, R8 = B
 */

.section .text
.align 16
.globl trmm
.type trmm, @function

trmm:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments to callee-saved registers */
    movq    %rdi, %r10        /* M_S */
    movq    %rsi, %r11        /* N_S */
    movq    %rcx, %r12        /* A_S */
    movq    %r8,  %r13        /* B_S */

    /* Alpha is passed in xmm0. Broadcast to ymm0 for vector use. */
    vbroadcastsd %xmm0, %ymm0     /* V_ALPHA = ymm0 = [alpha, alpha, alpha, alpha] */

    /* i = m - 1 */
    movq    %r10, %r9         /* I_IDX = m */
    decq    %r9
    jmp     .L_i_loop_test

.align 16
.L_i_loop:
    /* ROW_I = B_S + I_IDX * N_S * 8 */
    movq    %r9, %rax         /* TMP_IDX = I_IDX */
    imulq   %r11, %rax        /* TMP_IDX *= N_S */
    leaq    (%r13, %rax, 8), %rbp   /* ROW_I = %rbp */

    /* Initialize B[i][:] = alpha * B[i][:] */
    xorl    %eax, %eax                /* j byte offset = 0 */
    testq   %r11, %r11
    jle     .L_k_loop_start

.align 16
.L_vec_init:
    vmovupd (%rbp, %rax), %ymm4       /* V_SUM = load B[i][j..j+3] */
    vmulpd  %ymm0, %ymm4, %ymm4       /* V_SUM *= alpha */
    vmovupd %ymm4, (%rbp, %rax)       /* store B[i][j..j+3] */
    addq    $32, %rax
    cmpq    %r11, %rax
    jb      .L_vec_init

    /* Remainder loop for n not multiple of 4 */
    movq    %rax, %rdx
    subq    $32, %rdx
    cmpq    %r11, %rdx
    jge     .L_k_loop_start

.align 16
.L_scalar_init:
    vmovsd  (%rbp, %rax), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbp, %rax)
    addq    $8, %rax
    cmpq    %r11, %rax
    jb      .L_scalar_init

.align 16
.L_k_loop_start:
    /* k from i+1 to m-1 */
    movq    %r9, %rax         /* K_IDX = I_IDX */
    incq    %rax
    cmpq    %r10, %rax
    jge     .L_i_next

.align 16
.L_k_loop:
    /* Load A[k][i] : address = A_S + (K_IDX * M_S + I_IDX) * 8 */
    movq    %rax, %rdx        /* TMP_IDX = K_IDX */
    imulq   %r10, %rdx        /* TMP_IDX *= M_S */
    addq    %r9, %rdx         /* TMP_IDX += I_IDX */
    leaq    (%r12, %rdx, 8), %rdx   /* TMP_IDX = &A[k][i] */
    vmovsd  (%rdx), %xmm1
    vbroadcastsd %xmm1, %ymm1   /* V_AIK = ymm1 = [A[k][i], ...] */
    vmovsd  %xmm1, %xmm5        /* save scalar A[k][i] in xmm5 */

    /* ROW_K = B_S + K_IDX * N_S * 8 */
    movq    %rax, %rdx
    imulq   %r11, %rdx
    leaq    (%r13, %rdx, 8), %r14   /* ROW_K = %r14 */

    /* Vector update: B[i][j:j+3] += alpha * A[k][i] * B[k][j:j+3] */
    xorl    %edx, %edx                /* j byte offset = 0 */
    testq   %r11, %r11
    jle     .L_k_next

.align 16
.L_vec_update:
    vmovupd (%r14, %rdx), %ymm2       /* V_BKJ = B[k][j..j+3] */
    vmulpd  %ymm1, %ymm2, %ymm3       /* V_TEMP = A[k][i] * B[k][j..j+3] */
    vmulpd  %ymm0, %ymm3, %ymm3       /* V_TEMP *= alpha */
    vmovupd (%rbp, %rdx), %ymm4       /* V_SUM = B[i][j..j+3] */
    vaddpd  %ymm3, %ymm4, %ymm4       /* V_SUM += V_TEMP */
    vmovupd %ymm4, (%rbp, %rdx)       /* store B[i][j..j+3] */
    addq    $32, %rdx
    cmpq    %r11, %rdx
    jb      .L_vec_update

    /* Scalar remainder */
    movq    %rdx, %rdi
    subq    $32, %rdi
    cmpq    %r11, %rdi
    jge     .L_k_next

.align 16
.L_scalar_update:
    vmovsd  (%r14, %rdx), %xmm1       /* B[k][j] */
    vmulsd  %xmm5, %xmm1, %xmm1       /* A[k][i] * B[k][j] */
    vmulsd  %xmm0, %xmm1, %xmm1       /* alpha * ... */
    vmovsd  (%rbp, %rdx), %xmm2       /* B[i][j] */
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbp, %rdx)
    addq    $8, %rdx
    cmpq    %r11, %rdx
    jb      .L_scalar_update

.align 16
.L_k_next:
    incq    %rax
    cmpq    %r10, %rax
    jl      .L_k_loop

.align 16
.L_i_next:
    decq    %r9
    jns     .L_i_loop

.align 16
.L_i_loop_test:
    /* Loop entry test (for m=0 guard, though m>=1 per contract) */
    testq   %r9, %r9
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
