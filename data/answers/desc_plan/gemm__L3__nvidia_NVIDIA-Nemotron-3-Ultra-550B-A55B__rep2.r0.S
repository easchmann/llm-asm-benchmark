/*
 * gemm: C = beta * C + alpha * A * B
 * A: ni x nk, B: nk x nj, C: ni x nj (row-major)
 * System V AMD64 calling convention.
 */
.section .text
.global gemm
.type gemm, @function
gemm:
    /* ---------- Prologue: save callee-saved registers ---------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                /* stack slot for k_counter */

    /* ---------- Move arguments to callee-saved registers ---------- */
    movq    %rdi, %rbx              /* RBX = ni  */
    movq    %rsi, %rbp              /* RBP = nj  */
    movq    %rdx, %r12              /* R12 = nk  */
    movq    %rcx, %r13              /* R13 = C   */
    movq    %r8,  %r14              /* R14 = A   */
    movq    %r9,  %r15              /* R15 = B   */

    /* ---------- Broadcast alpha and beta to YMM0/YMM1 ---------- */
    vbroadcastsd  %xmm0, %ymm0      /* YMM0 = alpha (4 lanes) */
    vbroadcastsd  %xmm1, %ymm1      /* YMM1 = beta  (4 lanes) */

    /* ---------- Compute strides and nj_vector ---------- */
    movq    %rbp, %r9               /* R9  = nj */
    shlq    $3, %r9                 /* R9  = row_stride_C = nj * 8 (bytes) */
    movq    %r12, %r10              /* R10 = nk */
    shlq    $3, %r10                /* R10 = row_stride_A = nk * 8 (bytes) */
    movq    %rbp, %rdi              /* RDI = nj */
    andq    $-4, %rdi               /* RDI = nj_vector = nj & ~3 */

    /* ---------- Initialize row pointers and k state ---------- */
    movq    %r13, %rax              /* RAX = row_C = C */
    movq    %r15, %rcx              /* RCX = row_B = B */
    movq    %r14, %rdx              /* RDX = row_A = A */
    xorq    %rsi, %rsi              /* RSI = k_offset = 0 */
    movq    $0, (%rsp)              /* k_counter = 0 */

    /* ================================================================
     * 1) Beta-scaling pass: C <- beta * C
     * ================================================================ */
    testq   %rbx, %rbx
    jle     .L_accum_start          /* ni == 0 (not possible per spec, but safe) */

    movq    $0, %r11                /* R11 = i = 0 */
.L_beta_row:
    /* Vectorized part: process 4 doubles per iteration */
    testq   %rdi, %rdi
    jle     .L_beta_scalar
    xorq    %r8, %r8                /* R8 = j = 0 */
.L_beta_vec:
    vmovupd (%rax,%r8,8), %ymm2     /* load C[i][j..j+3] */
    vmulpd  %ymm1, %ymm2, %ymm2     /* C *= beta */
    vmovupd %ymm2, (%rax,%r8,8)     /* store back */
    addq    $4, %r8
    cmpq    %rdi, %r8
    jne     .L_beta_vec

    /* Scalar remainder for this row */
.L_beta_scalar:
    movq    %rdi, %r8               /* R8 = j = nj_vector */
.L_beta_scalar_loop:
    cmpq    %rbp, %r8
    jge     .L_beta_next_row
    movsd   (%rax,%r8,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rax,%r8,8)
    incq    %r8
    jmp     .L_beta_scalar_loop

.L_beta_next_row:
    addq    %r9, %rax               /* row_C += row_stride_C */
    incq    %r11
    cmpq    %rbx, %r11
    jne     .L_beta_row

    /* ================================================================
     * 2) Accumulation: C += alpha * A * B
     *    Loop order: k (outer) -> i -> j (inner, vectorized)
     * ================================================================ */
.L_accum_start:
    /* Re-initialize row pointers for accumulation */
    movq    %r13, %rax              /* row_C = C */
    movq    %r15, %rcx              /* row_B = B */
    movq    %r14, %rdx              /* row_A = A */
    xorq    %rsi, %rsi              /* k_offset = 0 */
    movq    $0, (%rsp)              /* k_counter = 0 */

.L_k_loop:
    movq    (%rsp), %r8             /* R8 = k_counter */
    cmpq    %r12, %r8
    jge     .L_done                 /* if k >= nk, done */

    /* Reset row pointers for this k */
    movq    %r14, %rdx              /* row_A = A */
    movq    %r13, %rax              /* row_C = C */
    movq    $0, %r11                /* R11 = i = 0 */

.L_i_loop:
    /* Load scalar A[i][k] and compute alpha * A[i][k] */
    vmovsd  (%rdx,%rsi), %xmm3      /* XMM3 = A[i][k] */
    vmulsd  %xmm0, %xmm3, %xmm3     /* XMM3 = alpha * A[i][k] */
    vbroadcastsd %xmm3, %ymm3       /* YMM3 = broadcast(alpha * A[i][k]) */

    /* Vectorized j-loop */
    testq   %rdi, %rdi
    jle     .L_j_scalar
    xorq    %r8, %r8                /* R8 = j = 0 */
.L_j_vec:
    vmovupd (%rcx,%r8,8), %ymm4     /* YMM4 = B[k][j..j+3] */
    vmovupd (%rax,%r8,8), %ymm5     /* YMM5 = C[i][j..j+3] */
    vfmadd231pd %ymm3, %ymm4, %ymm5 /* YMM5 += YMM3 * YMM4  (FMA) */
    vmovupd %ymm5, (%rax,%r8,8)     /* store C[i][j..j+3] */
    addq    $4, %r8
    cmpq    %rdi, %r8
    jne     .L_j_vec

    /* Scalar remainder j-loop */
.L_j_scalar:
    movq    %rdi, %r8               /* R8 = j = nj_vector */
.L_j_scalar_loop:
    cmpq    %rbp, %r8
    jge     .L_i_next
    vmovsd  (%rcx,%r8,8), %xmm4     /* XMM4 = B[k][j] */
    vmulsd  %xmm3, %xmm4, %xmm4     /* XMM4 *= alpha * A[i][k] */
    vaddsd  (%rax,%r8,8), %xmm4, %xmm5  /* XMM5 = C[i][j] + XMM4 */
    vmovsd  %xmm5, (%rax,%r8,8)     /* store C[i][j] */
    incq    %r8
    jmp     .L_j_scalar_loop

.L_i_next:
    addq    %r10, %rdx              /* row_A += row_stride_A */
    addq    %r9,  %rax              /* row_C += row_stride_C */
    incq    %r11
    cmpq    %rbx, %r11
    jne     .L_i_loop

    /* Advance to next k */
    addq    %r9, %rcx               /* row_B += row_stride_C (B is nk x nj) */
    addq    $8, %rsi                /* k_offset += 8 */
    incq    %r8                     /* k_counter++ */
    movq    %r8, (%rsp)
    jmp     .L_k_loop

.L_done:
    /* ---------- Epilogue ---------- */
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
