/*
 * gemm.S - General Matrix Multiplication (GEMM) kernel
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * Computes C := beta*C + alpha*A*B for row-major matrices.
 * A: ni x nk, B: nk x nj, C: ni x nj.
 * Uses AVX 256-bit instructions (no FMA).
 */

.section .text
.globl gemm
.type gemm, @function
gemm:
    /* Prologue: save callee-saved rbx */
    pushq   %rbx

    /* rbx = nj & -4 (end of vectorized column loop) */
    movq    %rsi, %rbx
    andq    $-4, %rbx

    /* Broadcast beta to all lanes of ymm5 */
    vbroadcastsd %xmm1, %ymm5

    /* Test if there are any rows (ni) */
    testq   %rdi, %rdi
    jz      .Lend_rows

.Lrow_loop:
    /* Scale current row of C by beta */
    /* Vector part: process 4 columns at a time */
    xorq    %rax, %rax
    testq   %rbx, %rbx
    jz      .Lscalar_beta

.Lvec_beta_loop:
    vmovupd (%rcx, %rax, 8), %ymm3      /* load C[i][j..j+3] */
    vmulpd  %ymm5, %ymm3, %ymm3         /* C *= beta */
    vmovupd %ymm3, (%rcx, %rax, 8)      /* store back */
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvec_beta_loop

/* Scalar remainder for beta scaling */
.Lscalar_beta:
    cmpq    %rsi, %rax
    jge     .Lend_beta

.Lscalar_beta_loop:
    vmovsd  (%rcx, %rax, 8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx, %rax, 8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lscalar_beta_loop

.Lend_beta:
    /* Loop over k (0 .. nk-1) */
    xorq    %r11, %r11                  /* k = 0 */
    movq    %r9, %r10                   /* r10 = B (row k pointer) */
    testq   %rdx, %rdx
    jz      .Lend_k_loop

.Lk_loop:
    /* s = alpha * A[i][k] */
    vmovsd  (%r8, %r11, 8), %xmm2       /* load A[i][k] */
    vmulsd  %xmm0, %xmm2, %xmm2         /* multiply by alpha */
    vbroadcastsd %xmm2, %ymm2           /* broadcast to ymm2 */

    /* Vector part over columns */
    xorq    %rax, %rax
    testq   %rbx, %rbx
    jz      .Lscalar_k

.Lvec_k_loop:
    vmovupd (%rcx, %rax, 8), %ymm3      /* load C[i][j..j+3] */
    vmovupd (%r10, %rax, 8), %ymm4      /* load B[k][j..j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4         /* ymm4 = s * B[k][j..j+3] */
    vaddpd  %ymm4, %ymm3, %ymm3         /* C += s * B */
    vmovupd %ymm3, (%rcx, %rax, 8)      /* store C */
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvec_k_loop

/* Scalar remainder for k-loop */
.Lscalar_k:
    cmpq    %rsi, %rax
    jge     .Lend_k_iter

.Lscalar_k_loop:
    vmovsd  (%rcx, %rax, 8), %xmm3      /* load C[i][j] */
    vmovsd  (%r10, %rax, 8), %xmm4      /* load B[k][j] */
    vmulsd  %xmm2, %xmm4, %xmm4         /* xmm4 = s * B[k][j] */
    vaddsd  %xmm4, %xmm3, %xmm3         /* C += s * B */
    vmovsd  %xmm3, (%rcx, %rax, 8)      /* store C */
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lscalar_k_loop

.Lend_k_iter:
    /* Advance B row pointer to next k */
    leaq    (%r10, %rsi, 8), %r10       /* r10 += 8*nj */
    incq    %r11
    cmpq    %rdx, %r11
    jl      .Lk_loop

.Lend_k_loop:
    /* Advance C and A row pointers to next i */
    leaq    (%rcx, %rsi, 8), %rcx       /* C += 8*nj */
    leaq    (%r8, %rdx, 8), %r8         /* A += 8*nk */
    decq    %rdi
    jnz     .Lrow_loop

.Lend_rows:
    /* Clean up AVX state */
    vzeroupper
    popq    %rbx
    ret
