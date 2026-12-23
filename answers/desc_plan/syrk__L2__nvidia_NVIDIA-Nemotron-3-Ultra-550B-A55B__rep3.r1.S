/*
 * syrk - Symmetric rank-k update: C = alpha * A * A^T + beta * C (lower triangle only)
 * 
 * Arguments (System V AMD64 ABI):
 *   RDI = n (long)
 *   RSI = m (long)
 *   XMM0 = alpha (double)
 *   XMM1 = beta (double)
 *   RDX = C (double*)
 *   RCX = A (const double*)
 * 
 * C is n x n, A is n x m, both row-major.
 * Only lower triangle of C (j <= i) is updated.
 */

.section .text
.global syrk
.type syrk, @function
syrk:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Argument setup */
    movq    %rdi, %rbx          /* RBX = n */
    movq    %rsi, %rbp          /* RBP = m */
    movq    %rdx, %r12          /* R12 = C base */
    movq    %rcx, %r13          /* R13 = A base */

    /* Precompute strides in bytes */
    movq    %rbx, %r10
    shlq    $3, %r10            /* R10 = stride_n = n * 8 */
    movq    %rbp, %r11
    shlq    $3, %r11            /* R11 = stride_m = m * 8 */

    /* Vector loop limit = m & ~3 (largest multiple of 4 <= m) */
    movq    %rbp, %rsi
    andq    $-4, %rsi           /* RSI = vec_limit */

    /* Initial row pointers for i = 0 */
    movq    %r13, %r9           /* R9 = row_i_A = A_base */
    movq    %r12, %rdx          /* RDX = row_i_C = C_base */

    xorq    %r14, %r14          /* R14 = i = 0 */

.L_outer_i:
    cmpq    %r14, %rbx
    jge     .L_done

    /* Middle loop initialization for this i */
    xorq    %r15, %r15          /* R15 = j = 0 */
    movq    %r13, %rax          /* RAX = row_j_A = A_base (j = 0) */
    movq    %rdx, %rcx          /* RCX = c_ij = row_i_C (j = 0) */

.L_middle_j:
    cmpq    %r15, %r14
    jl      .L_next_i           /* if j > i, go to next i */

    /* Compute dot product of row i and row j */
    vxorpd  %ymm2, %ymm2, %ymm2 /* YMM2 = vector accumulator = 0 */
    vxorpd  %xmm6, %xmm6, %xmm6 /* XMM6 = scalar accumulator = 0 */
    xorq    %r8, %r8            /* R8 = k = 0 */

.L_vec_loop:
    cmpq    %r8, %rsi
    jae     .L_scalar_loop      /* k >= vec_limit -> exit vector loop */

    vmovupd (%r9,%r8,8), %ymm3      /* load A[i][k..k+3] */
    vmovupd (%rax,%r8,8), %ymm4     /* load A[j][k..k+3] */
    vmulpd  %ymm3, %ymm4, %ymm5     /* element-wise product */
    vaddpd  %ymm5, %ymm2, %ymm2     /* accumulate */
    addq    $4, %r8
    jmp     .L_vec_loop

.L_scalar_loop:
    cmpq    %r8, %rbp
    jae     .L_reduce         /* k >= m -> exit scalar loop */

    vmovsd  (%r9,%r8,8), %xmm3      /* A[i][k] */
    vmovsd  (%rax,%r8,8), %xmm4     /* A[j][k] */
    vmulsd  %xmm3, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm6, %xmm6     /* scalar accumulate */
    incq    %r8
    jmp     .L_scalar_loop

.L_reduce:
    /* Horizontal sum of YMM2 -> scalar in XMM2[0] */
    vextractf128 $1, %ymm2, %xmm7   /* high 128 bits */
    vaddpd       %xmm7, %xmm2, %xmm2 /* add low and high -> [d0+d2, d1+d3] */
    vmovhlps     %xmm2, %xmm7        /* move high 64 bits to low */
    vaddsd       %xmm7, %xmm2, %xmm2 /* xmm2[0] = d0+d1+d2+d3 */
    vaddsd       %xmm2, %xmm6, %xmm6 /* total dot product in XMM6 */

    /* C[i][j] = alpha * dot + beta * C[i][j] */
    vmovsd  (%rcx), %xmm7             /* load C[i][j] */
    vmulsd  %xmm0, %xmm6, %xmm6       /* dot * alpha */
    vmulsd  %xmm1, %xmm7, %xmm7       /* C[i][j] * beta */
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%rcx)             /* store result */

    /* Advance j */
    incq    %r15
    addq    %r11, %rax                /* row_j_A += stride_m */
    addq    $8, %rcx                  /* c_ij += 8 */
    jmp     .L_middle_j

.L_next_i:
    addq    %r11, %r9                 /* row_i_A += stride_m */
    addq    %r10, %rdx                /* row_i_C += stride_n */
    incq    %r14
    jmp     .L_outer_i

.L_done:
    vzeroupper                        /* avoid SSE/AVX transition penalty */

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
