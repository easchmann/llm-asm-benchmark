/*
 * void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B, const double *C,
 *          double *D)
 *
 * Performs: D = beta * D + alpha * A * B * C
 * tmp is used to store the intermediate result A * B (size ni * nj)
 *
 * Matrices are stored row-major:
 *   A: ni x nk
 *   B: nk x nj
 *   C: nj x nl
 *   D: ni x nl (input and output)
 *   tmp: ni x nj (scratch)
 */
.section .text
.balign 32
.type mm2,@function
.globl mm2

mm2:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Register mapping (System V AMD64 ABI):
     *  %rdi = ni
     *  %rsi = nj
     *  %rdx = nk
     *  %rcx = nl
     *  xmm0 = alpha
     *  xmm1 = beta
     *  %r8  = tmp
     *  %r9  = A
     *  Stack (after 6 pushes, RSP+48): B at 0(%rsp), C at 8(%rsp), D at 16(%rsp)
     */

    movq    %rdi, %r13        /* r13 = ni */
    movq    %rsi, %r14        /* r14 = nj */
    movq    %rdx, %r15        /* r15 = nk */
    movq    %rcx, %r12        /* r12 = nl */
    /* r8  = tmp (A*B) */
    /* r9  = A */

    movq    48(%rsp), %r10    /* r10 = B (5th integer arg) */
    movq    56(%rsp), %r11    /* r11 = C (6th integer arg) */
    movq    64(%rsp), %rbx    /* rbx = D (7th integer arg) */

    /* Broadcast alpha and beta to all lanes of YMM registers */
    vbroadcastsd  %xmm0, %ymm0    /* ymm0 = alpha */
    vbroadcastsd  %xmm1, %ymm1    /* ymm1 = beta */

    /* ================================================================
     * Step 1: Compute tmp = alpha * A * B  (ni x nj)
     * A is ni x nk, B is nk x nj
     * Loop order: i (ni) -> j (nj, vectorized by 4) -> k (nk)
     * ================================================================ */

    /* Outer loop over i (rows of A and tmp) */
    xorq    %rax, %rax            /* rax = i = 0 */
.L_i_loop:
    cmpq    %r13, %rax
    jae     .L_i_done

    /* Loop over j (columns of B and tmp), vectorized by 4 (YMM = 4 doubles) */
    xorq    %rdx, %rdx            /* rdx = j = 0 */
.L_j_vec_loop:
    cmpq    %r14, %rdx
    jae     .L_j_vec_done

    /* Check if we have 4 elements remaining */
    movq    %r14, %rcx
    subq    %rdx, %rcx
    cmpq    $4, %rcx
    jl      .L_j_vec_done

    /* Initialize accumulator for tmp[i, j:j+3] */
    vxorpd  %ymm2, %ymm2, %ymm2   /* ymm2 = 0 */

    /* Inner loop over k (nk) */
    xorq    %rcx, %rcx            /* rcx = k = 0 */
.L_k_loop:
    cmpq    %r15, %rcx
    jae     .L_k_done

    /* Load A[i, k] (scalar) and broadcast to YMM */
    /* A is at r9 + (i * nk + k) * 8 */
    movq    %rax, %rsi
    imulq   %r15, %rsi            /* rsi = i * nk */
    addq    %rcx, %rsi            /* rsi = i * nk + k */
    vmovsd  (%r9, %rsi, 8), %xmm3 /* xmm3 = A[i, k] */
    vbroadcastsd %xmm3, %ymm3     /* ymm3 = [A[i,k], A[i,k], A[i,k], A[i,k]] */

    /* Load B[k, j:j+3] (4 doubles) */
    /* B is at r10 + (k * nj + j) * 8 */
    movq    %rcx, %rsi
    imulq   %r14, %rsi            /* rsi = k * nj */
    addq    %rdx, %rsi            /* rsi = k * nj + j */
    vmovupd (%r10, %rsi, 8), %ymm4 /* ymm4 = B[k, j:j+3] */

    /* Multiply and accumulate: ymm2 += ymm3 * ymm4 */
    vmulpd  %ymm4, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    incq    %rcx
    jmp     .L_k_loop

.L_k_done:
    /* Multiply by alpha and store to tmp[i, j:j+3] */
    vmulpd  %ymm0, %ymm2, %ymm2   /* ymm2 *= alpha */
    /* tmp address: r8 + (i * nj + j) * 8 */
    movq    %rax, %rsi
    imulq   %r14, %rsi            /* rsi = i * nj */
    addq    %rdx, %rsi            /* rsi = i * nj + j */
    vmovupd %ymm2, (%r8, %rsi, 8)

    /* Next j chunk (4 elements) */
    addq    $4, %rdx
    jmp     .L_j_vec_loop

.L_j_vec_done:
    /* Handle remaining j elements (nj % 4 != 0) with scalar code */
    cmpq    %r14, %rdx
    jae     .L_i_next

.L_j_scalar_loop:
    /* Scalar accumulation for tmp[i, j] */
    vxorpd  %xmm2, %xmm2, %xmm2   /* xmm2 = 0 */

    xorq    %rcx, %rcx            /* rcx = k = 0 */
.L_k_scalar_loop:
    cmpq    %r15, %rcx
    jae     .L_k_scalar_done

    /* Load A[i, k] */
    movq    %rax, %rsi
    imulq   %r15, %rsi
    addq    %rcx, %rsi
    vmovsd  (%r9, %rsi, 8), %xmm3

    /* Load B[k, j] */
    movq    %rcx, %rsi
    imulq   %r14, %rsi
    addq    %rdx, %rsi
    vmovsd  (%r10, %rsi, 8), %xmm4

    /* Multiply and accumulate */
    vmulsd  %xmm4, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    incq    %rcx
    jmp     .L_k_scalar_loop

.L_k_scalar_done:
    /* Multiply by alpha and store to tmp[i, j] */
    vmulsd  %xmm0, %xmm2, %xmm2
    movq    %rax, %rsi
    imulq   %r14, %rsi
    addq    %rdx, %rsi
    vmovsd  %xmm2, (%r8, %rsi, 8)

    incq    %rdx
    cmpq    %r14, %rdx
    jb      .L_j_scalar_loop

.L_i_next:
    incq    %rax
    jmp     .L_i_loop

.L_i_done:

/* ================================================================
 * Step 2: Compute D = beta * D + tmp * C
 * tmp is ni x nj, C is nj x nl, D is ni x nl
 * Loop order: i (ni) -> l (nl, vectorized by 4) -> j (nj)
 * ================================================================ */

    /* Outer loop over i (rows of tmp and D) */
    xorq    %rax, %rax            /* rax = i = 0 */
.L_i2_loop:
    cmpq    %r13, %rax
    jae     .L_i2_done

    /* Loop over l (columns of C and D), vectorized by 4 */
    xorq    %rdx, %rdx            /* rdx = l = 0 */
.L_l_vec_loop:
    cmpq    %r12, %rdx
    jae     .L_l_vec_done

    /* Check if we have 4 elements remaining */
    movq    %r12, %rcx
    subq    %rdx, %rcx
    cmpq    $4, %rcx
    jl      .L_l_vec_done

    /* Load beta * D[i, l:l+3] into accumulator ymm2 */
    /* D address: rbx + (i * nl + l) * 8 */
    movq    %rax, %rsi
    imulq   %r12, %rsi            /* rsi = i * nl */
    addq    %rdx, %rsi            /* rsi = i * nl + l */
    vmovupd (%rbx, %rsi, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2   /* ymm2 = beta * D[i, l:l+3] */

    /* Inner loop over j (nj) */
    xorq    %rcx, %rcx            /* rcx = j = 0 */
.L_j2_loop:
    cmpq    %r14, %rcx
    jae     .L_j2_done

    /* Load tmp[i, j] (scalar) and broadcast */
    /* tmp address: r8 + (i * nj + j) * 8 */
    movq    %rax, %rsi
    imulq   %r14, %rsi            /* rsi = i * nj */
    addq    %rcx, %rsi            /* rsi = i * nj + j */
    vmovsd  (%r8, %rsi, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3     /* ymm3 = tmp[i, j] */

    /* Load C[j, l:l+3] (4 doubles) */
    /* C address: r11 + (j * nl + l) * 8 */
    movq    %rcx, %rsi
    imulq   %r12, %rsi            /* rsi = j * nl */
    addq    %rdx, %rsi            /* rsi = j * nl + l */
    vmovupd (%r11, %rsi, 8), %ymm4 /* ymm4 = C[j, l:l+3] */

    /* Accumulate: ymm2 += ymm3 * ymm4 */
    vmulpd  %ymm4, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    incq    %rcx
    jmp     .L_j2_loop

.L_j2_done:
    /* Store result to D[i, l:l+3] */
    movq    %rax, %rsi
    imulq   %r12, %rsi
    addq    %rdx, %rsi
    vmovupd %ymm2, (%rbx, %rsi, 8)

    /* Next l chunk */
    addq    $4, %rdx
    jmp     .L_l_vec_loop

.L_l_vec_done:
    /* Handle remaining l elements (nl % 4 != 0) with scalar code */
    cmpq    %r12, %rdx
    jae     .L_i2_next

.L_l_scalar_loop:
    /* Load beta * D[i, l] */
    movq    %rax, %rsi
    imulq   %r12, %rsi
    addq    %rdx, %rsi
    vmovsd  (%rbx, %rsi, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2   /* xmm2 = beta * D[i, l] */

    /* Inner loop over j (nj) */
    xorq    %rcx, %rcx            /* rcx = j = 0 */
.L_j2_scalar_loop:
    cmpq    %r14, %rcx
    jae     .L_j2_scalar_done

    /* Load tmp[i, j] */
    movq    %rax, %rsi
    imulq   %r14, %rsi
    addq    %rcx, %rsi
    vmovsd  (%r8, %rsi, 8), %xmm3

    /* Load C[j, l] */
    movq    %rcx, %rsi
    imulq   %r12, %rsi
    addq    %rdx, %rsi
    vmovsd  (%r11, %rsi, 8), %xmm4

    /* Accumulate */
    vmulsd  %xmm4, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    incq    %rcx
    jmp     .L_j2_scalar_loop

.L_j2_scalar_done:
    /* Store result to D[i, l] */
    movq    %rax, %rsi
    imulq   %r12, %rsi
    addq    %rdx, %rsi
    vmovsd  %xmm2, (%rbx, %rsi, 8)

    incq    %rdx
    cmpq    %r12, %rdx
    jb      .L_l_scalar_loop

.L_i2_next:
    incq    %rax
    jmp     .L_i2_loop

.L_i2_done:

/* ================================================================
 * Cleanup and return
 * ================================================================ */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
