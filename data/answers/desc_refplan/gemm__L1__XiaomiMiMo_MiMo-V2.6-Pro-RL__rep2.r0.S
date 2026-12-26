#
# gemm(ni, nj, nk, alpha, beta, C, A, B)
#
#   C[i][j] = beta * C[i][j] + sum_k alpha * A[i][k] * B[k][j]
#
# System V AMD64 ABI:
#   edi  = ni          rsi  = nj          rdx  = nk
#   rcx  = C           r8   = A           r9   = B
#   xmm0 = alpha       xmm1 = beta
#
# All matrices are row-major; A is ni x nk, B is nk x nj, C is ni x nj.
#
# Clobbered: rbx is saved/restored (callee-saved).
# Vectorisation: AVX / AVX2, 256-bit, unaligned loads/stores, mul+add (no FMA).
#

        .section .text
        .globl  gemm
        .type   gemm, @function

gemm:
        pushq   %rbx

        # rsi keeps nj for the rest of the function (row strides / bounds).
        # rbx = nj & ~3 : number of columns handled by the vector loops.
        movq    %rsi, %rbx
        andq    $-4, %rbx

        # ymm5 = beta broadcast over 4 double lanes (xmm1 / ymm1 untouched).
        vbroadcastsd %xmm1, %ymm5

        # ---------------------------------------------------------------
        # Row loop over i = 0 .. ni-1
        #   rdi : rows remaining
        #   rcx : current row of C
        #   r8  : current row of A
        # ---------------------------------------------------------------
.Lrow:

        # ---------- 1) C[i][j] *= beta ---------------------------------
        xorl    %eax, %eax                 # j = 0
        testq   %rbx, %rbx
        je      .Lbeta_scalar

.Lbeta_vec:
        vmovupd (%rcx,%rax,8), %ymm3
        vmulpd  %ymm5, %ymm3, %ymm3
        vmovupd %ymm3, (%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %rbx, %rax
        jb      .Lbeta_vec

.Lbeta_scalar:
        cmpq    %rsi, %rax
        jae     .Lk_init
.Lbeta_scalar_loop:
        vmovsd  (%rcx,%rax,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, (%rcx,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Lbeta_scalar_loop

        # ---------- 2) for k = 0 .. nk-1 ------------------------------
.Lk_init:
        xorl    %r11d, %r11d               # k = 0
        movq    %r9, %r10                  # r10 -> row k of B

.Lk_loop:
        cmpq    %rdx, %r11
        jae     .Lnext_row

        # s = alpha * A[i][k], broadcast in ymm2, kept scalar in xmm6
        vmovsd  (%r8,%r11,8), %xmm6
        vmulsd  %xmm0, %xmm6, %xmm6
        vbroadcastsd %xmm6, %ymm2

        # C[i][j] += s * B[k][j]
        xorl    %eax, %eax
        testq   %rbx, %rbx
        je      .Lacc_scalar

.Lacc_vec:
        vmovupd (%rcx,%rax,8), %ymm3       # C row chunk
        vmovupd (%r10,%rax,8), %ymm4       # B row chunk
        vmulpd  %ymm2, %ymm4, %ymm4        # s * B[k][j..j+3]
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %rbx, %rax
        jb      .Lacc_vec

.Lacc_scalar:
        cmpq    %rsi, %rax
        jae     .Lacc_done
.Lacc_scalar_loop:
        vmovsd  (%rcx,%rax,8), %xmm3
        vmovsd  (%r10,%rax,8), %xmm4
        vmulsd  %xmm6, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%rcx,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Lacc_scalar_loop

.Lacc_done:
        leaq    (%r10,%rsi,8), %r10        # next row of B
        incq    %r11                       # ++k
        jmp     .Lk_loop

        # ---------- next row of C and A --------------------------------
.Lnext_row:
        leaq    (%rcx,%rsi,8), %rcx        # C row += nj
        leaq    (%r8,%rdx,8), %r8          # A row += nk
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        popq    %rbx
        ret

        .size   gemm, .-gemm
