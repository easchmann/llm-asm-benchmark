/* syrk.S - Compute alpha*A*A^T + beta*C for lower triangle of C */
/* System V AMD64 ABI, GNU Assembler, AT&T syntax */

.globl syrk
.type syrk, @function
syrk:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    /* Arguments:
       RDI = n, RSI = m, XMM0 = alpha, XMM1 = beta,
       RDX = C, RCX = A
    */
    movq    %rdi, %r10          /* r10 = n */
    movq    %rsi, %r11          /* r11 = m */

    /* Compute m_vec = m & -4 (largest multiple of 4 <= m) */
    movq    %r11, %rax
    andq    $-4, %rax
    movq    %rax, %r13          /* r13 = m_vec */

    /* Outer loop over i (0 .. n-1) */
    xorq    %r8, %r8            /* r8 = i = 0 */
.L_i_loop:
    cmpq    %r8, %r10
    jge     .L_i_done

    /* Compute i_m8 = i * m * 8 -> base address offset for row i of A */
    movq    %r8, %rax
    imulq   %r11, %rax
    shlq    $3, %rax
    movq    %rax, %rbx          /* rbx = i_m8 */

    /* Precompute Base_i = A + i_m8 (address of A[i][0]) */
    leaq    (%rcx, %rbx), %rsi  /* rsi = Base_i */

    /* Compute i_n8 = i * n * 8 -> base address offset for row i of C */
    movq    %r8, %rax
    imulq   %r10, %rax
    shlq    $3, %rax
    movq    %rax, %r12          /* r12 = i_n8 */

    /* Inner loop over j = 0 .. i */
    xorq    %r9, %r9            /* r9 = j = 0 */
.L_j_loop:
    cmpq    %r9, %r8
    jl      .L_j_done           /* if j > i, exit inner loop */

    /* Compute j_m8 = j * m * 8 */
    movq    %r9, %rax
    imulq   %r11, %rax
    shlq    $3, %rax            /* rax = j_m8 */

    /* Precompute Base_j = A + j_m8 (address of A[j][0]) */
    leaq    (%rcx, %rax), %rdi  /* rdi = Base_j */

    /* Dot product of row i and row j of A */
    vxorpd  %ymm4, %ymm4, %ymm4 /* clear vector accumulator (ymm4) */

    /* Vectorized loop over k (step 4) using AVX2 */
    xorq    %rax, %rax          /* rax = k = 0 */
.L_k_vec_loop:
    cmpq    %rax, %r13
    jge     .L_k_vec_done       /* if k >= m_vec, done */

    /* Load A[i][k..k+3] into ymm5, multiply with A[j][k..k+3], accumulate into ymm4 */
    vmovupd (%rsi, %rax, 8), %ymm5
    vmulpd  (%rdi, %rax, 8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    addq    $4, %rax            /* k += 4 */
    jmp     .L_k_vec_loop
.L_k_vec_done:

    /* Horizontal sum of ymm4 -> xmm4 (low 64 bits hold sum) */
    vextractf128 $1, %ymm4, %xmm5   /* high 128 bits -> xmm5 */
    vaddpd  %xmm5, %xmm4, %xmm4     /* xmm4 = [s0+s2, s1+s3] */
    vmovhlps %xmm4, %xmm4, %xmm5    /* xmm5 = high 64 bits of xmm4 (s1+s3) */
    vaddsd  %xmm5, %xmm4, %xmm4     /* xmm4 low = total sum */

    /* Remainder loop for k = m_vec .. m-1 (scalar multiply-add) */
    /* rax already holds m_vec */
.L_k_rem_loop:
    cmpq    %rax, %r11
    jge     .L_k_rem_done       /* if k >= m, done */

    vmovsd  (%rsi, %rax, 8), %xmm5
    vmulsd  (%rdi, %rax, 8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    incq    %rax
    jmp     .L_k_rem_loop
.L_k_rem_done:

    /* Multiply dot product by alpha */
    vmulsd  %xmm0, %xmm4, %xmm4  /* xmm4 = alpha * dot */

    /* Compute C[i][j] address: C + i_n8 + j*8 */
    leaq    (%rdx, %r12), %rax   /* rax = C_row_i_base */
    vmovsd  (%rax, %r9, 8), %xmm5 /* load C[i][j] */

    /* Compute beta * C[i][j] + alpha * dot */
    vmulsd  %xmm1, %xmm5, %xmm5  /* xmm5 = beta * C_old */
    vaddsd  %xmm5, %xmm4, %xmm4  /* xmm4 = alpha*dot + beta*C_old */

    /* Store result */
    vmovsd  %xmm4, (%rax, %r9, 8)

    incq    %r9                 /* j++ */
    jmp     .L_j_loop
.L_j_done:

    incq    %r8                 /* i++ */
    jmp     .L_i_loop
.L_i_done:

    /* Clean up upper state for SSE compatibility */
    vzeroupper

    /* Restore callee-saved registers */
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size syrk, .-syrk
