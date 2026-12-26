# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V args: ni=rdi, nj=rsi, nk=rdx, C=rcx, A=r8, B=r9,
#                alpha=xmm0, beta=xmm1
#
# AVX (no FMA): C row scaled by beta, then for each k the product
# alpha * A[i][k] is broadcast and added across the row of C.

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %r12

        movq    %rsi, %rbx
        andq    $-4, %rbx               # rbx = (nj & -4): end of vector part
        movq    %rsi, %r12
        shlq    $3, %r12                # r12 = 8*nj (row stride in bytes)

        vbroadcastsd %xmm1, %ymm5       # ymm5 = beta broadcast

.Lrow:                                  # one row i of C
        # ---- scale C[i][*] by beta ----
        xorl    %eax, %eax
        cmpq    %rbx, %rax
        jae     .Lbeta_scal
.Lbeta_vloop:
        vmulpd  (%rcx,%rax,8), %ymm5, %ymm3
        vmovupd %ymm3, (%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %rbx, %rax
        jb      .Lbeta_vloop
.Lbeta_scal:
        cmpq    %rsi, %rax
        jae     .Lkinit
.Lbeta_sloop:
        vmulsd  (%rcx,%rax,8), %xmm1, %xmm3
        vmovsd  %xmm3, (%rcx,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Lbeta_sloop

        # ---- accumulate alpha * A[i][k] * B[k][*] over k ----
.Lkinit:
        xorl    %r11d, %r11d            # r11 = k
        movq    %r9, %r10               # r10 = row k of B
.Lkloop:
        cmpq    %rdx, %r11
        jae     .Lrownext
        vmulsd  (%r8,%r11,8), %xmm0, %xmm2   # s = alpha * A[i][k]
        vbroadcastsd %xmm2, %ymm2
        xorl    %eax, %eax
        cmpq    %rbx, %rax
        jae     .Lkscal
.Lk_vloop:
        vmulpd  (%r10,%rax,8), %ymm2, %ymm4
        vaddpd  (%rcx,%rax,8), %ymm4, %ymm3
        vmovupd %ymm3, (%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %rbx, %rax
        jb      .Lk_vloop
.Lkscal:
        cmpq    %rsi, %rax
        jae     .Lknext
.Lk_sloop:
        vmulsd  (%r10,%rax,8), %xmm2, %xmm3
        vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%rcx,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Lk_sloop
.Lknext:
        incq    %r11
        addq    %r12, %r10              # next row of B
        jmp     .Lkloop

.Lrownext:
        addq    %r12, %rcx              # next row of C
        leaq    (%r8,%rdx,8), %r8       # next row of A
        decq    %rdi
        jnz     .Lrow

        popq    %r12
        popq    %rbx
        vzeroupper
        ret
        .size   gemm, . - gemm
