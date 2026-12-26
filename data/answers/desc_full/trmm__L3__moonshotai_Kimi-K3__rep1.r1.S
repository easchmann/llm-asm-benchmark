    .text
    .globl  trmm
    .type   trmm, @function
/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * Computes B := alpha * A^T * B where A is unit lower triangular (m x m)
 * and B is m x n, both row-major, B updated in place.
 *
 * Result row i:
 *     B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * Result row i reads only original rows k >= i of B, and step i only
 * writes row i, so iterating i in increasing order is safe in place.
 */
trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    leaq    (,%rsi,8), %r8          /* r8  = 8*n = row pitch of B (bytes) */
    leaq    (,%rdi,8), %r9          /* r9  = 8*m = row pitch of A (bytes) */

    vunpcklpd %xmm0, %xmm0, %xmm0   /* ymm7 = [alpha, alpha, alpha, alpha] */
    vinsertf128 $1, %xmm0, %ymm0, %ymm7

    xorq    %rbx, %rbx              /* i = 0 */
.L_i_loop:
    cmpq    %rdi, %rbx
    jge     .L_i_done

    movq    %rbx, %r10              /* r10 = &B[i][0] */
    imulq   %r8, %r10
    addq    %rcx, %r10

    movq    %rbx, %r14              /* r14 = &A[i][i]; the k walk starts at */
    imulq   %r9, %r14               /* &A[i+1][i] = r14 + r9 (diagonal and */
    addq    %rdx, %r14              /* everything above it is never read). */
    leaq    (%r14,%rbx,8), %r14

    xorq    %rax, %rax              /* j = 0 */

/* ---------------- blocks of 8 columns ---------------- */
.L_blk8_test:
    movq    %rsi, %r11
    subq    %rax, %r11
    cmpq    $8, %r11
    jl      .L_blk4_test

    vmovupd (%r10,%rax,8), %ymm0    /* acc0 = B[i][j   .. j+3] */
    vmovupd 32(%r10,%rax,8), %ymm1  /* acc1 = B[i][j+4 .. j+7] */

    leaq    (%r14,%r9), %r13        /* r13 = &A[i+1][i]; advance by r9      */
    leaq    (%r10,%r8), %r15        /* r15 = &B[i+1][0]; advance by r8      */
    leaq    1(%rbx), %r12           /* k = i+1 */
.L_k8_loop:
    cmpq    %rdi, %r12
    jge     .L_k8_done
    vbroadcastsd (%r13), %ymm6      /* A[k][i] */
    vmovupd (%r15,%rax,8), %ymm2
    vmovupd 32(%r15,%rax,8), %ymm3
    vmulpd  %ymm6, %ymm2, %ymm2
    vmulpd  %ymm6, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    %r9, %r13
    addq    %r8, %r15
    incq    %r12
    jmp     .L_k8_loop
.L_k8_done:
    vmulpd  %ymm7, %ymm0, %ymm0     /* acc *= alpha */
    vmulpd  %ymm7, %ymm1, %ymm1
    vmovupd %ymm0, (%r10,%rax,8)
    vmovupd %ymm1, 32(%r10,%rax,8)
    addq    $8, %rax
    jmp     .L_blk8_test

/* ---------------- blocks of 4 columns ---------------- */
.L_blk4_test:
    movq    %rsi, %r11
    subq    %rax, %r11
    cmpq    $4, %r11
    jl      .L_scalar_test

    vmovupd (%r10,%rax,8), %ymm0    /* acc = B[i][j .. j+3] */

    leaq    (%r14,%r9), %r13        /* &A[i+1][i] */
    leaq    (%r10,%r8), %r15        /* &B[i+1][0] */
    leaq    1(%rbx), %r12
.L_k4_loop:
    cmpq    %rdi, %r12
    jge     .L_k4_done
    vbroadcastsd (%r13), %ymm6      /* A[k][i] */
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    %r9, %r13
    addq    %r8, %r15
    incq    %r12
    jmp     .L_k4_loop
.L_k4_done:
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax,8)
    addq    $4, %rax
    jmp     .L_blk4_test

/* ---------------- remaining columns, scalar ---------------- */
.L_scalar_test:
    cmpq    %rsi, %rax
    jge     .L_row_done

    vmovsd  (%r10,%rax,8), %xmm0    /* acc = B[i][j] */

    leaq    (%r14,%r9), %r13        /* &A[i+1][i] */
    leaq    (%r10,%r8), %r15        /* &B[i+1][0] */
    leaq    1(%rbx), %r12
.L_ks_loop:
    cmpq    %rdi, %r12
    jge     .L_ks_done
    vmovsd  (%r15,%rax,8), %xmm2    /* B[k][j] */
    vmulsd  (%r13), %xmm2, %xmm2    /* A[k][i] * B[k][j] */
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    %r9, %r13
    addq    %r8, %r15
    incq    %r12
    jmp     .L_ks_loop
.L_ks_done:
    vmulsd  %xmm7, %xmm0, %xmm0     /* alpha * acc */
    vmovsd  %xmm0, (%r10,%rax,8)
    incq    %rax
    jmp     .L_scalar_test

.L_row_done:
    incq    %rbx
    jmp     .L_i_loop

.L_i_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
