/* gemm.S - x86-64 AVX2 implementation of gemm
 * C = beta*C + alpha*A*B
 * A: ni x nk, B: nk x nj, C: ni x nj (row-major)
 */

.section .text
.globl gemm
.type gemm, @function
gemm:
    /* ---------- Prologue: save callee-saved registers ---------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---------- Argument register mapping (System V AMD64) ----------
     * RDI = ni, RSI = nj, RDX = nk
     * XMM0 = alpha, XMM1 = beta
     * RCX = C, R8 = A, R9 = B
     * --------------------------------------------------------------- */
    movq    %rdi, %r12        /* ni  */
    movq    %rsi, %r13        /* nj  */
    movq    %rdx, %r14        /* nk  */
    movq    %rcx, %r15        /* C   */
    /* R8 = A, R9 = B already in place */

    /* ---------- Compute strides (bytes) ---------- */
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, %r10        /* stride_A = nk * 8 */

    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %r11        /* stride_B = stride_C = nj * 8 */

    /* ---------- Broadcast scalars to 256-bit vectors ---------- */
    vbroadcastsd  %xmm0, %ymm0        /* alpha in all 4 lanes */
    vbroadcastsd  %xmm1, %ymm1        /* beta  in all 4 lanes */

    /* ================================================================
     * Pass 1: Scale C by beta   (C = beta * C)
     * ================================================================ */
    xorq    %rbp, %rbp                /* i = 0 */
.Lscale_i_loop:
    /* base_C_i = C + i * stride_C */
    movq    %rbp, %rax
    imulq   %r11, %rax
    addq    %r15, %rax                /* RAX = base_C_i */
    movq    %rax, %rdx                /* RDX = current pointer */

    /* Vector loop: process 4 doubles (32 bytes) per iteration */
    movq    %r13, %rax
    shrq    $2, %rax                  /* vector_count = nj / 4 */
    testq   %rax, %rax
    jz      .Lscale_remainder

.Lscale_vec_loop:
    vmovupd (%rdx), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4       /* * beta */
    vmovupd %ymm4, (%rdx)
    addq    $32, %rdx                 /* advance 4 doubles */
    decq    %rax
    jnz     .Lscale_vec_loop

    /* Remainder loop: 1-3 elements */
.Lscale_remainder:
    movq    %r13, %rax
    andq    $3, %rax                  /* remainder_count = nj % 4 */
    testq   %rax, %rax
    jz      .Lscale_next_i

.Lscale_scalar_loop:
    movsd   (%rdx), %xmm4
    mulsd   %xmm1, %xmm4              /* * beta */
    movsd   %xmm4, (%rdx)
    addq    $8, %rdx
    decq    %rax
    jnz     .Lscale_scalar_loop

.Lscale_next_i:
    incq    %rbp
    cmpq    %r12, %rbp
    jl      .Lscale_i_loop

    /* ================================================================
     * Pass 2: C += alpha * A * B
     * ================================================================ */
    xorq    %rbx, %rbx                /* k = 0 */
.Lgemm_k_loop:
    /* base_B_k = B + k * stride_B */
    movq    %rbx, %rax
    imulq   %r11, %rax
    addq    %r9, %rax                 /* RAX = base_B_k */
    movq    %rax, %rdx                /* RDX = base_B_k (keep for inner loop) */

    xorq    %rbp, %rbp                /* i = 0 */
.Lgemm_i_loop:
    /* A_ik_addr = A + i * stride_A + k * 8 */
    movq    %rbp, %rax
    imulq   %r10, %rax                /* i * stride_A */
    leaq    (%r8, %rax), %rax         /* A + i*stride_A */
    leaq    (%rax, %rbx, 8), %rax     /* + k*8 */
    /* RAX = &A[i][k] */

    /* base_C_i = C + i * stride_C */
    movq    %rbp, %rcx
    imulq   %r11, %rcx
    addq    %r15, %rcx                /* RCX = base_C_i */

    /* Broadcast A[i][k] to YMM2 (and XMM2 for scalar) */
    vbroadcastsd (%rax), %ymm2

    /* Inner loop pointers (set before trip-count test so remainder works) */
    movq    %rdx, %rsi                /* RSI = B pointer (base_B_k) */
    movq    %rcx, %rdi                /* RDI = C pointer (base_C_i) */

    /* Inner vector loop over j (step 4) */
    movq    %r13, %rax
    shrq    $2, %rax                  /* vector_count = nj / 4 */
    testq   %rax, %rax
    jz      .Lgemm_remainder

.Lgemm_vec_loop:
    vmovupd (%rsi), %ymm3             /* load B[k][j:j+4] */
    vmulpd  %ymm2, %ymm3, %ymm3       /* * A[i][k] */
    vmulpd  %ymm0, %ymm3, %ymm3       /* * alpha */
    vmovupd (%rdi), %ymm4             /* load C[i][j:j+4] */
    vaddpd  %ymm3, %ymm4, %ymm4       /* accumulate */
    vmovupd %ymm4, (%rdi)             /* store */

    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rax
    jnz     .Lgemm_vec_loop

    /* Remainder loop (1-3 elements) */
.Lgemm_remainder:
    movq    %r13, %rax
    andq    $3, %rax                  /* remainder_count = nj % 4 */
    testq   %rax, %rax
    jz      .Lgemm_next_i

.Lgemm_scalar_loop:
    movsd   (%rsi), %xmm3             /* B[k][j] */
    mulsd   %xmm2, %xmm3              /* * A[i][k] */
    mulsd   %xmm0, %xmm3              /* * alpha */
    movsd   (%rdi), %xmm4             /* C[i][j] */
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .Lgemm_scalar_loop

.Lgemm_next_i:
    incq    %rbp
    cmpq    %r12, %rbp
    jl      .Lgemm_i_loop

    incq    %rbx
    cmpq    %r14, %rbx
    jl      .Lgemm_k_loop

    /* ---------- Epilogue: restore callee-saved registers ---------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
