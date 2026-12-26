/* gemm.S - AVX2 implementation of general matrix multiplication */

/*
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * Calling convention (System V AMD64 ABI):
 *   RDI = ni, RSI = nj, RDX = nk
 *   XMM0 = alpha, XMM1 = beta
 *   RCX = C, R8 = A, R9 = B
 */

.section .text
.balign 32
.globl gemm
.type gemm, @function

gemm:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments into callee-saved registers */
    movq    %rdi, %r12          /* R12 = ni */
    movq    %rsi, %r13          /* R13 = nj */
    movq    %rdx, %r14          /* R14 = nk */
    /* RCX = C, R8 = A, R9 = B already in place */
    /* XMM0 = alpha, XMM1 = beta */

    /* Broadcast alpha and beta to YMM registers */
    vbroadcastsd    %xmm0, %ymm0        /* YMM0 = alpha_vec (4 copies) */
    vbroadcastsd    %xmm1, %ymm1        /* YMM1 = beta_vec  (4 copies) */

    /* Compute strides: stride_A = nk * 8, stride_BC = nj * 8 */
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, %r10          /* R10 = stride_A = nk * 8 */

    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %r11          /* R11 = stride_BC = nj * 8 */

    /* Precompute nj - 4 for vector loop bound (unsigned) */
    movq    %r13, %rbp
    subq    $4, %rbp            /* RBP = nj - 4 */

    /* Outer loop: i = 0 .. ni-1 */
    xorq    %rdi, %rdi          /* RDI = i = 0 */
.L_i_loop:
    /* Compute row pointers for this i:
     *   R15 = A + i * stride_A
     *   RBX = C + i * stride_BC
     * Use RAX as scratch to avoid modifying strides.
     */
    movq    %r10, %rax          /* stride_A */
    imulq   %rdi, %rax
    addq    %r8, %rax
    movq    %rax, %r15          /* R15 = A_row */

    movq    %r11, %rax          /* stride_BC */
    imulq   %rdi, %rax
    addq    %rcx, %rax
    movq    %rax, %rbx          /* RBX = C_row */

    /* ---- Scale C_row by beta (vector + scalar remainder) ---- */
    xorq    %rdx, %rdx          /* RDX = j = 0 */

    /* Check if nj >= 4 for vector loop */
    cmpq    $4, %r13
    jl      .L_scale_scalar

.L_scale_vec:
    vmovupd (%rbx,%rdx,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%rbx,%rdx,8)
    addq    $4, %rdx
    cmpq    %rbp, %rdx
    jbe     .L_scale_vec

.L_scale_scalar:
    cmpq    %r13, %rdx
    jge     .L_scale_done
    vmovsd  (%rbx,%rdx,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx,%rdx,8)
    incq    %rdx
    jmp     .L_scale_scalar

.L_scale_done:
    /* ---- Middle loop: k = 0 .. nk-1 ---- */
    xorq    %rsi, %rsi          /* RSI = k = 0 */
.L_k_loop:
    /* Load A[i][k] and broadcast to YMM2, then multiply by alpha */
    vmovsd  (%r15,%rsi,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2         /* YMM2 = alpha * A[i][k] */

    /* B_row = B + k * stride_BC (use RAX as scratch) */
    movq    %r11, %rax          /* stride_BC */
    imulq   %rsi, %rax
    addq    %r9, %rax
    movq    %rax, %r10          /* R10 = B_row (reuse R10 as scratch) */

    /* Inner loop: j vectorized by 4 */
    xorq    %rdx, %rdx          /* RDX = j = 0 */

    /* Check if nj >= 4 for vector loop */
    cmpq    $4, %r13
    jl      .L_j_scalar

.L_j_vec:
    vmovupd (%r10,%rdx,8), %ymm3        /* B[k][j:j+4] */
    vmovupd (%rbx,%rdx,8), %ymm4        /* C[i][j:j+4] */
    vfmadd231pd %ymm2, %ymm3, %ymm4     /* C += (alpha*A_ik) * B */
    vmovupd %ymm4, (%rbx,%rdx,8)
    addq    $4, %rdx
    cmpq    %rbp, %rdx
    jbe     .L_j_vec

.L_j_scalar:
    cmpq    %r13, %rdx
    jge     .L_j_done
    vmovsd  (%r10,%rdx,8), %xmm3
    vmovsd  (%rbx,%rdx,8), %xmm4
    vfmadd231sd %xmm2, %xmm3, %xmm4     /* scalar FMA */
    vmovsd  %xmm4, (%rbx,%rdx,8)
    incq    %rdx
    jmp     .L_j_scalar

.L_j_done:
    /* Next k */
    incq    %rsi
    cmpq    %r14, %rsi
    jl      .L_k_loop

    /* Next i */
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .L_i_loop

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
