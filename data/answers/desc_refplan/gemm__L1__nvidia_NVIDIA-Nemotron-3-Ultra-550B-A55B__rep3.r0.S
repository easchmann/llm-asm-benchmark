/*
 * GEMM implementation in x86-64 assembly (AVX2)
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * System V AMD64 ABI calling convention.
 * Matrices are row-major. C is updated in-place: C = beta*C + alpha*A*B.
 */
.section .text
.globl gemm
.type gemm, @function
gemm:
    pushq   %rbx                    # save callee-saved register

    vbroadcastsd %xmm1, %ymm5       # ymm5 = broadcast(beta) for row scaling

    movq    %rsi, %rbx              # rbx = nj
    andq    $-4, %rbx               # rbx = nj & -4 (end of vector part)

    testq   %rdi, %rdi              # ni == 0?
    jz      .Lend

.Lrow_loop:
    /* Scale current row of C by beta */
    /* Vector part: j = 0 .. rbx-1 step 4 */
    xorq    %rax, %rax
.Lscale_vec:
    cmpq    %rbx, %rax
    jge     .Lscale_vec_done
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lscale_vec
.Lscale_vec_done:

    /* Scalar part: j = rbx .. nj-1 */
    movq    %rbx, %rax
.Lscale_scalar:
    cmpq    %rsi, %rax
    jge     .Lscale_scalar_done
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lscale_scalar
.Lscale_scalar_done:

    /* Inner loop over k */
    xorq    %r11, %r11              # k = 0
    movq    %r9, %r10               # r10 = B (base pointer)
    testq   %rdx, %rdx
    jz      .Lk_loop_done
.Lk_loop:
    /* s = alpha * A[i][k] */
    vmovsd  (%r8,%r11,8), %xmm2     # load A[i][k]
    vmulsd  %xmm0, %xmm2, %xmm2     # multiply by alpha
    vbroadcastsd %xmm2, %ymm2       # broadcast s to ymm2

    /* Vector part over columns */
    xorq    %rax, %rax
.Lvec_col_loop:
    cmpq    %rbx, %rax
    jge     .Lvec_col_done
    vmovupd (%r10,%rax,8), %ymm3    # load B[k][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm4     # ymm4 = s * B vector
    vmovupd (%rcx,%rax,8), %ymm3    # load C[i][j..j+3]
    vaddpd  %ymm4, %ymm3, %ymm3     # C += s*B
    vmovupd %ymm3, (%rcx,%rax,8)    # store back
    addq    $4, %rax
    jmp     .Lvec_col_loop
.Lvec_col_done:

    /* Scalar part over remaining columns */
    movq    %rbx, %rax
.Lscalar_col_loop:
    cmpq    %rsi, %rax
    jge     .Lscalar_col_done
    vmovsd  (%r10,%rax,8), %xmm3    # load B[k][j]
    vmulsd  %xmm2, %xmm3, %xmm3     # multiply by s
    vmovsd  (%rcx,%rax,8), %xmm4    # load C[i][j]
    vaddsd  %xmm3, %xmm4, %xmm4     # add
    vmovsd  %xmm4, (%rcx,%rax,8)    # store
    incq    %rax
    jmp     .Lscalar_col_loop
.Lscalar_col_done:

    /* Next k */
    incq    %r11
    leaq    (%r10,%rsi,8), %r10     # r10 += 8*nj (next row of B)
    cmpq    %rdx, %r11
    jl      .Lk_loop
.Lk_loop_done:

    /* Advance to next row of C and A */
    leaq    (%rcx,%rsi,8), %rcx     # rcx += 8*nj
    leaq    (%r8,%rdx,8), %r8       # r8  += 8*nk

    decq    %rdi
    jnz     .Lrow_loop

.Lend:
    popq    %rbx
    vzeroupper
    ret

.size gemm, .-gemm
