/*
 * Cholesky decomposition in x86-64 assembly (AT&T syntax).
 * Computes A = L * L^T for symmetric positive definite matrix A.
 * On success, lower triangle of A overwritten with L, upper unchanged, returns 0.
 * On failure (not positive definite), returns k+1 where leading (k+1)x(k+1) submatrix fails.
 *
 * Uses AVX2 (256-bit YMM registers) for vectorized dot products.
 * System V AMD64 ABI, no external calls.
 */
.section .text
.globl cholesky
.type cholesky, @function
cholesky:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments: rdi = n, rsi = A */
    movq    %rdi, %r12            /* n */
    movq    %rsi, %r13            /* base address of A */
    testq   %r12, %r12
    jle     error_return          /* n <= 0 (should not happen per spec) */

    /* stride = n * 8 (bytes per row) */
    movq    %r12, %r14
    salq    $3, %r14              /* r14 = stride */

    xorq    %rbx, %rbx            /* k = 0 */
    movq    %r13, %rbp            /* row_k_start = base */

outer_loop:
    cmpq    %rbx, %r12
    jge     success               /* k >= n -> done */

    /* Address of diagonal element A[k][k] */
    leaq    (%rbp, %rbx, 8), %rax /* diag_addr = row_k_start + k*8 */

    /* Load A[k][k] */
    movsd   (%rax), %xmm0

    /* If k == 0, skip sum of squares */
    testq   %rbx, %rbx
    jz      compute_sqrt

    /* ================================================================
     * Compute sum_{j=0}^{k-1} (L[k][j])^2 using vectorized loop
     * ================================================================ */
    vxorpd  %ymm1, %ymm1, %ymm1   /* vector accumulator = 0 */
    xorq    %rcx, %rcx            /* j = 0 */
    movq    %rbx, %r8
    shrq    $2, %r8               /* r8 = k / 4 (full vectors) */
    testq   %r8, %r8
    jz      square_scalar_only

square_vector_loop:
    vmovupd (%rbp, %rcx, 8), %ymm2    /* load 4 elements from row k */
    vmulpd  %ymm2, %ymm2, %ymm2       /* square */
    vaddpd  %ymm2, %ymm1, %ymm1       /* accumulate */
    addq    $4, %rcx
    decq    %r8
    jnz     square_vector_loop

square_scalar_only:
    /* Horizontal sum of vector part (4 lanes -> 1 scalar) */
    vextractf128 $1, %ymm1, %xmm2     /* high 128 bits */
    vaddpd  %xmm2, %xmm1, %xmm1       /* add high to low */
    vhaddpd %xmm1, %xmm1, %xmm1       /* xmm1[0] = sum of 4 lanes */

    /* Scalar remainder (0..3 elements) */
    vxorpd  %xmm2, %xmm2, %xmm2       /* scalar sum = 0 */
    cmpq    %rcx, %rbx
    jbe     square_sum_done
    movsd   (%rbp, %rcx, 8), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    addq    $1, %rcx
    cmpq    %rcx, %rbx
    jbe     square_sum_done
    movsd   (%rbp, %rcx, 8), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    addq    $1, %rcx
    cmpq    %rcx, %rbx
    jbe     square_sum_done
    movsd   (%rbp, %rcx, 8), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    addq    $1, %rcx

square_sum_done:
    addsd   %xmm2, %xmm1              /* add scalar remainder */
    subsd   %xmm1, %xmm0              /* A[k][k] -= sum */

compute_sqrt:
    /* Check positive definiteness */
    vxorpd  %xmm1, %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     not_positive_definite     /* if A[k][k] <= 0 -> fail */

    /* Compute sqrt and store back */
    vsqrtsd %xmm0, %xmm0, %xmm0
    movsd   %xmm0, (%rax)

    /* Save L_kk for division in off-diagonal step */
    vmovapd %xmm0, %xmm15             /* copy whole xmm register */

    /* ================================================================
     * Off-diagonal: for i = k+1 .. n-1, compute L[i][k]
     * ================================================================ */
    leaq    (%rbp, %r14), %rsi        /* row_i_start = row_k_start + stride */
    leaq    1(%rbx), %rdi             /* i = k+1 */

    cmpq    %rdi, %r12
    jle     next_k                    /* no off-diagonal elements if k+1 >= n */

offdiag_loop:
    /* Address of A[i][k] */
    leaq    (%rsi, %rbx, 8), %rax     /* &A[i][k] */
    movsd   (%rax), %xmm0             /* load A[i][k] */

    /* If k == 0, skip dot product */
    testq   %rbx, %rbx
    jz      compute_offdiag

    /* ------------------------------------------------------------
     * Dot product of row_i[0..k-1] and row_k[0..k-1]
     * ------------------------------------------------------------ */
    vxorpd  %ymm1, %ymm1, %ymm1       /* vector accumulator = 0 */
    xorq    %rcx, %rcx                /* j = 0 */
    movq    %rbx, %r8
    shrq    $2, %r8                   /* r8 = k / 4 */
    testq   %r8, %r8
    jz      dot_scalar_only

dot_vector_loop:
    vmovupd (%rbp, %rcx, 8), %ymm2    /* load 4 from row k */
    vmovupd (%rsi, %rcx, 8), %ymm3    /* load 4 from row i */
    vmulpd  %ymm2, %ymm3, %ymm2       /* multiply */
    vaddpd  %ymm2, %ymm1, %ymm1       /* accumulate */
    addq    $4, %rcx
    decq    %r8
    jnz     dot_vector_loop

dot_scalar_only:
    /* Horizontal sum of vector part */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1       /* xmm1[0] = vector sum */

    /* Scalar remainder */
    vxorpd  %xmm2, %xmm2, %xmm2       /* scalar sum = 0 */
    cmpq    %rcx, %rbx
    jbe     dot_sum_done
    movsd   (%rbp, %rcx, 8), %xmm3
    movsd   (%rsi, %rcx, 8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    addq    $1, %rcx
    cmpq    %rcx, %rbx
    jbe     dot_sum_done
    movsd   (%rbp, %rcx, 8), %xmm3
    movsd   (%rsi, %rcx, 8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    addq    $1, %rcx
    cmpq    %rcx, %rbx
    jbe     dot_sum_done
    movsd   (%rbp, %rcx, 8), %xmm3
    movsd   (%rsi, %rcx, 8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    addq    $1, %rcx

dot_sum_done:
    addsd   %xmm2, %xmm1              /* total dot product */
    subsd   %xmm1, %xmm0              /* A[i][k] -= dot */

compute_offdiag:
    /* Divide by L_kk and store */
    divsd   %xmm15, %xmm0
    movsd   %xmm0, (%rax)

    /* Next row i */
    addq    %r14, %rsi                /* row_i_start += stride */
    incq    %rdi                      /* i++ */
    cmpq    %rdi, %r12
    jg      offdiag_loop

next_k:
    /* Advance to next k */
    addq    %r14, %rbp                /* row_k_start += stride */
    incq    %rbx
    jmp     outer_loop

not_positive_definite:
    /* Return k+1 */
    movq    %rbx, %rax
    incq    %rax
    jmp     cleanup

success:
    xorq    %rax, %rax                /* return 0 */

cleanup:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

error_return:
    movq    $1, %rax                  /* n <= 0, treat as failure */
    jmp     cleanup

.size cholesky, .-cholesky
