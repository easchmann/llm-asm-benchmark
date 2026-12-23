/*
 * gemm.S - Matrix multiplication C = alpha * A * B + beta * C
 * A: ni x nk, B: nk x nj, C: ni x nj (row-major)
 * System V AMD64 ABI, AVX2 (no AVX-512)
 */
.section .text
.globl gemm
.type gemm, @function

gemm:
    /* Prologue: save callee-saved rbx */
    pushq   %rbx

    /* rbx = nj & -4 (end of vector part) */
    movq    %rsi, %rbx
    andq    $-4, %rbx

    /* Broadcast beta to ymm5 for vector scaling */
    vbroadcastsd %xmm1, %ymm5

    /* Outer loop over rows i (rdi = ni) */
    testq   %rdi, %rdi
    jz      .L_end_rows

.L_row_loop:
    /* Scale current row of C by beta */
    /* Vector part: j = 0 .. rbx-1 step 4 */
    testq   %rbx, %rbx
    jz      .L_beta_scalar
    xorl    %eax, %eax                /* j = 0 */
.L_beta_vec:
    vmovupd (%rcx,%rax,8), %ymm3      /* load C[i][j..j+3] */
    vmulpd  %ymm5, %ymm3, %ymm3       /* C *= beta */
    vmovupd %ymm3, (%rcx,%rax,8)      /* store */
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .L_beta_vec

    /* Scalar part: j = rbx .. nj-1 */
.L_beta_scalar:
    movq    %rbx, %rax                /* j = rbx */
    cmpq    %rsi, %rax
    jge     .L_beta_done
.L_beta_scl:
    vmovsd  (%rcx,%rax,8), %xmm3      /* load C[i][j] */
    mulsd   %xmm1, %xmm3              /* C *= beta */
    vmovsd  %xmm3, (%rcx,%rax,8)      /* store */
    incq    %rax
    cmpq    %rsi, %rax
    jl      .L_beta_scl

.L_beta_done:
    /* Inner loop over k */
    xorq    %r11, %r11                /* k = 0 */
    movq    %r9, %r10                 /* r10 = B + k * nj * 8 (starts at B) */
    testq   %rdx, %rdx
    jz      .L_k_done

.L_k_loop:
    /* s = alpha * A[i][k] */
    vmovsd  (%r8,%r11,8), %xmm2       /* load A[i][k] */
    mulsd   %xmm0, %xmm2              /* s = alpha * A[i][k] */
    vbroadcastsd %xmm2, %ymm2         /* broadcast s to ymm2 */

    /* Vector part over j */
    testq   %rbx, %rbx
    jz      .L_k_scalar
    xorl    %eax, %eax                /* j = 0 */
.L_k_vec:
    vmovupd (%rcx,%rax,8), %ymm3      /* load C[i][j..j+3] */
    vmovupd (%r10,%rax,8), %ymm4      /* load B[k][j..j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4       /* s * B[k][j..j+3] */
    vaddpd  %ymm4, %ymm3, %ymm3       /* C += s * B */
    vmovupd %ymm3, (%rcx,%rax,8)      /* store */
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .L_k_vec

    /* Scalar part over j */
.L_k_scalar:
    movq    %rbx, %rax                /* j = rbx */
    cmpq    %rsi, %rax
    jge     .L_k_scl_done
.L_k_scl:
    vmovsd  (%rcx,%rax,8), %xmm3      /* load C[i][j] */
    vmovsd  (%r10,%rax,8), %xmm4      /* load B[k][j] */
    mulsd   %xmm2, %xmm4              /* s * B[k][j] */
    addsd   %xmm4, %xmm3              /* C += s * B */
    vmovsd  %xmm3, (%rcx,%rax,8)      /* store */
    incq    %rax
    cmpq    %rsi, %rax
    jl      .L_k_scl

.L_k_scl_done:
    incq    %r11
    leaq    (%r10,%rsi,8), %r10       /* r10 += 8 * nj (next row of B) */
    cmpq    %rdx, %r11
    jl      .L_k_loop

.L_k_done:
    /* Advance to next row of C and A */
    leaq    (%rcx,%rsi,8), %rcx       /* rcx += 8 * nj */
    leaq    (%r8,%rdx,8), %r8         /* r8  += 8 * nk */

    decq    %rdi
    jnz     .L_row_loop

.L_end_rows:
    /* Epilogue */
    popq    %rbx
    vzeroupper
    ret

.size gemm, .-gemm
