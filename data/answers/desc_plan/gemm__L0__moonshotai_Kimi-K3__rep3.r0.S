/*
 * gemm: C = alpha*A*B + beta*C  (row-major doubles)
 *
 *   void gemm(long ni, long nj, long nk, double alpha, double beta,
 *             double *C, const double *A, const double *B)
 *
 * System V AMD64 argument registers:
 *   rdi = ni        rsi = nj        rdx = nk
 *   xmm0 = alpha    xmm1 = beta
 *   rcx = C         r8 = A          r9 = B
 *
 * Register allocation after the prologue:
 *   rbx = i                     r10 = &C[i*nj]     (walks C rows)
 *   rbp = &B[k*nj+j] (walking)  r11 = &C[i*nj+j]   (walking)
 *   r12 = nj*8                  r13 = nk*8
 *   r14 = nj>>2                 r15 = nj&3
 *   rax = &A[i*nk+k] (walking)  rsi = end of current A row
 *   rdx = inner loop counter
 *   ymm0 = alpha x4             ymm1 = beta x4
 *   ymm2 = alpha*A[i*nk+k] x4   ymm3/ymm4 = temporaries
 */
    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* derived constants (before rsi/rdx are repurposed) */
    movq    %rsi, %r12
    shlq    $3, %r12                /* r12 = nj*8  (B/C row stride) */
    movq    %rdx, %r13
    shlq    $3, %r13                /* r13 = nk*8  (A row stride) */
    movq    %rsi, %r14
    shrq    $2, %r14                /* r14 = nj >> 2 (vectors per row) */
    movq    %rsi, %r15
    andq    $3, %r15                /* r15 = nj & 3  (tail doubles) */

    movq    %rcx, %r10              /* C row base */
    movq    %r9, %rbp               /* B walk pointer */
    movq    %r8, %rax               /* A walk pointer */
    xorl    %ebx, %ebx              /* i = 0 */

    /* ymm0 = alpha in all lanes, ymm1 = beta in all lanes
       (low lane of xmm0/xmm1 stays alpha/beta for the scalar tails) */
    vunpcklpd   %xmm0, %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0
    vunpcklpd   %xmm1, %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1

    jmp     .L_i_test

.L_i_loop:
    leaq    (%rax,%r13), %rsi       /* rsi = end of current A row */

    /* ---- scale row: C[i*nj+j] *= beta ---- */
    movq    %r10, %r11
    movq    %r14, %rdx
    testq   %rdx, %rdx
    jz      .L_scale_tail_init
.L_scale_vec:
    vmovupd (%r11), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%r11)
    addq    $32, %r11
    decq    %rdx
    jnz     .L_scale_vec
.L_scale_tail_init:
    movq    %r15, %rdx
    testq   %rdx, %rdx
    jz      .L_scale_done
.L_scale_tail:
    vmulsd  (%r11), %xmm1, %xmm3
    vmovsd  %xmm3, (%r11)
    addq    $8, %r11
    decq    %rdx
    jnz     .L_scale_tail
.L_scale_done:

    movq    %r9, %rbp               /* restart B walk at B[0] */
    jmp     .L_k_test

.L_k_loop:
    /* ymm2 = alpha * A[i*nk+k] in every lane (incl. xmm2 low lane) */
    vbroadcastsd (%rax), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2

    /* ---- C[i*nj+j] += alpha*A[i*nk+k] * B[k*nj+j] ---- */
    movq    %r10, %r11
    movq    %r14, %rdx
    testq   %rdx, %rdx
    jz      .L_acc_tail_init
.L_acc_vec:
    vmovupd (%r11), %ymm3
    vmulpd  (%rbp), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r11)
    addq    $32, %r11
    addq    $32, %rbp
    decq    %rdx
    jnz     .L_acc_vec
.L_acc_tail_init:
    movq    %r15, %rdx
    testq   %rdx, %rdx
    jz      .L_acc_done
.L_acc_tail:
    vmulsd  (%rbp), %xmm2, %xmm4
    vaddsd  (%r11), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11)
    addq    $8, %r11
    addq    $8, %rbp
    decq    %rdx
    jnz     .L_acc_tail
.L_acc_done:
    addq    $8, %rax                /* next A element */
.L_k_test:
    cmpq    %rsi, %rax              /* rax < a_end ? */
    jb      .L_k_loop

    addq    %r12, %r10              /* next C row */
    incq    %rbx                    /* i++ */
.L_i_test:
    cmpq    %rdi, %rbx
    jl      .L_i_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
