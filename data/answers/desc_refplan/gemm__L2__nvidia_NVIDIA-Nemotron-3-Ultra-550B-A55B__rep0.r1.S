/* gemm.S - matrix multiplication C = alpha*A*B + beta*C
 * 
 * System V AMD64 calling convention:
 *   rdi = ni, rsi = nj, rdx = nk
 *   rcx = C, r8 = A, r9 = B
 *   xmm0 = alpha, xmm1 = beta
 */

.section .text
.align 16
.globl gemm
.type gemm, @function

gemm:
    /* Prologue: save callee-saved rbx */
    pushq   %rbx

    /* rbx = nj & -4 (end of vector part, multiple of 4) */
    movq    %rsi, %rbx
    andq    $-4, %rbx

    /* Broadcast beta to all four lanes of ymm5 */
    vbroadcastsd %xmm1, %ymm5

    /* xmm0 = alpha, xmm1 = beta (keep for scalar parts) */
    /* rdi = ni (row counter) */
    /* rcx = current row of C */
    /* r8  = current row of A */
    /* r9  = base of B (constant) */

    testq   %rdi, %rdi
    jz      .L_return

.L_row_loop:
    /* ----- Scale current row of C by beta ----- */
    /* Vector part: j = 0 .. rbx-1 step 4 */
    xorq    %rax, %rax                /* j = 0 */
    testq   %rbx, %rbx
    jz      .L_beta_scalar
.L_beta_vec:
    vmovupd (%rcx,%rax,8), %ymm3      /* load 4 doubles from C */
    vmulpd  %ymm5, %ymm3, %ymm3       /* multiply by beta */
    vmovupd %ymm3, (%rcx,%rax,8)      /* store back */
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .L_beta_vec

    /* Scalar part: j = rbx .. nj-1 */
.L_beta_scalar:
    cmpq    %rsi, %rax
    jge     .L_beta_done
.L_beta_scloop:
    vmovsd  (%rcx,%rax,8), %xmm2      /* load C[i][j] */
    vmulsd  %xmm1, %xmm2, %xmm2       /* multiply by beta */
    vmovsd  %xmm2, (%rcx,%rax,8)      /* store back */
    incq    %rax
    cmpq    %rsi, %rax
    jl      .L_beta_scloop

.L_beta_done:
    /* ----- Loop over k (0 .. nk-1) ----- */
    xorq    %r11, %r11                /* k = 0 */
    movq    %r9, %r10                 /* r10 = pointer to row k of B */

    testq   %rdx, %rdx
    jz      .L_k_done

.L_k_loop:
    /* s = alpha * A[i][k] */
    vmovsd  (%r8,%r11,8), %xmm2       /* load A[i][k] */
    vmulsd  %xmm0, %xmm2, %xmm2       /* multiply by alpha */
    vbroadcastsd %xmm2, %ymm2         /* broadcast to ymm2 */

    /* Vector part over columns j */
    xorq    %rax, %rax                /* j = 0 */
    testq   %rbx, %rbx
    jz      .L_k_scalar
.L_k_vec:
    vmovupd (%rcx,%rax,8), %ymm3      /* load C[i][j..j+3] */
    vmovupd (%r10,%rax,8), %ymm4      /* load B[k][j..j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4       /* s * B[k][j..j+3] */
    vaddpd  %ymm4, %ymm3, %ymm3       /* C += s*B */
    vmovupd %ymm3, (%rcx,%rax,8)      /* store C[i][j..j+3] */
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .L_k_vec

    /* Scalar part over remaining columns */
.L_k_scalar:
    cmpq    %rsi, %rax
    jge     .L_k_scalar_done
.L_k_scloop:
    vmovsd  (%rcx,%rax,8), %xmm3      /* C[i][j] */
    vmovsd  (%r10,%rax,8), %xmm4      /* B[k][j] */
    vmulsd  %xmm2, %xmm4, %xmm4       /* s * B[k][j] */
    vaddsd  %xmm4, %xmm3, %xmm3       /* C += s*B */
    vmovsd  %xmm3, (%rcx,%rax,8)      /* store */
    incq    %rax
    cmpq    %rsi, %rax
    jl      .L_k_scloop

.L_k_scalar_done:
    /* Next k */
    incq    %r11
    /* r10 += nj * 8 (advance to next row of B) */
    leaq    (%r10,%rsi,8), %r10
    cmpq    %rdx, %r11
    jl      .L_k_loop

.L_k_done:
    /* Advance to next row of C and A */
    leaq    (%rcx,%rsi,8), %rcx       /* C row += nj * 8 */
    leaq    (%r8,%rdx,8), %r8         /* A row += nk * 8 */
    decq    %rdi
    jnz     .L_row_loop

.L_return:
    vzeroupper
    popq    %rbx
    ret

.size gemm, .-gemm
