# ============================================================================
#  void gemm(long ni, long nj, long nk, double alpha, double beta,
#            double *C, const double *A, const double *B)
#
#  C = alpha * (A * B) + beta * C
#  A: ni x nk, B: nk x nj, C: ni x nj, all row-major, C updated in place.
#
#  GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
#  Uses only plain AVX (VEX 128/256-bit) instructions: no AVX2, no FMA,
#  no AVX-512, and no external calls.
#
#  Arguments: rdi=ni  rsi=nj  rdx=nk  xmm0=alpha  xmm1=beta
#             rcx=C   r8=A    r9=B
#
#  Only caller-saved registers are used, so nothing needs to be preserved.
#  Per output element the operations occur in exactly the same order as in
#  the plain C loop  acc += A[i][k]*B[k][j];  C = alpha*acc + beta*C
#  (no reassociation, no fused multiply-add).
# ============================================================================

        .text
        .p2align 4
        .globl  gemm
        .type   gemm, @function
gemm:
        testq   %rdi, %rdi              # (defensive) ni == 0
        je      .Lzero
        testq   %rsi, %rsi              # (defensive) nj == 0
        je      .Lzero
        testq   %rdx, %rdx              # (defensive) nk == 0
        je      .Lzero

        sub     $32, %rsp               # 0(%rsp) alpha, 8(%rsp) beta, 16(%rsp) nk
        vmovsd  %xmm0, (%rsp)
        vmovsd  %xmm1, 8(%rsp)
        movq    %rdx, 16(%rsp)
        vbroadcastsd (%rsp), %ymm10     # ymm10 = alpha in every lane
        vbroadcastsd 8(%rsp), %ymm11    # ymm11 = beta  in every lane
        movq    %rsi, %r11
        shlq    $3, %r11                # r11 = nj*8 (bytes per row of B and C)

# -----------------------------------------------------------------------
# rdi = rows remaining, rcx = current C row, r8 = current A row
# rdx = byte offset of the current column block inside the row
# -----------------------------------------------------------------------
.Lrow:
        xorl    %edx, %edx              # start each row at column 0

.L16blk:                                # -------- blocks of 16 columns --------
        leaq    128(%rdx), %rax         # rax = end offset of this block
        cmpq    %r11, %rax
        ja      .L4blk                  # would run past the row end
        movq    16(%rsp), %rsi          # rsi = k counter = nk
        leaq    (%r9,%rdx), %r10        # r10 = &B[0][j]
        movq    %r8, %rax               # rax = &A[i][0]
        vpxor   %ymm0, %ymm0, %ymm0     # acc  cols j   .. j+3
        vpxor   %ymm1, %ymm1, %ymm1     # acc  cols j+4 .. j+7
        vpxor   %ymm6, %ymm6, %ymm6     # acc  cols j+8 .. j+11
        vpxor   %ymm7, %ymm7, %ymm7     # acc  cols j+12.. j+15
        .p2align 4
.L16k:
        vbroadcastsd (%rax), %ymm2      # broadcast A[i][k]
        vmovupd (%r10), %ymm3           # B[k][j   .. j+3 ]
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%r10), %ymm4         # B[k][j+4 .. j+7 ]
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        vmovupd 64(%r10), %ymm5         # B[k][j+8 .. j+11]
        vmulpd  %ymm2, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm6, %ymm6
        vmovupd 96(%r10), %ymm8         # B[k][j+12.. j+15]
        vmulpd  %ymm2, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm7, %ymm7
        addq    %r11, %r10              # -> next row of B
        addq    $8, %rax                # -> next element of the A row
        decq    %rsi
        jne     .L16k
# scale by alpha, add beta*C, store:
        vmulpd  %ymm10, %ymm0, %ymm0
        vmulpd  %ymm10, %ymm1, %ymm1
        vmulpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm10, %ymm7, %ymm7
        vmovupd (%rcx,%rdx), %ymm3
        vmulpd  %ymm11, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%rcx,%rdx), %ymm4
        vmulpd  %ymm11, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        vmovupd 64(%rcx,%rdx), %ymm5
        vmulpd  %ymm11, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm6, %ymm6
        vmovupd 96(%rcx,%rdx), %ymm8
        vmulpd  %ymm11, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm7, %ymm7
        vmovupd %ymm0, (%rcx,%rdx)
        vmovupd %ymm1, 32(%rcx,%rdx)
        vmovupd %ymm6, 64(%rcx,%rdx)
        vmovupd %ymm7, 96(%rcx,%rdx)
        addq    $128, %rdx
        jmp     .L16blk

.L4blk:                                 # -------- blocks of 4 columns --------
        leaq    32(%rdx), %rax
        cmpq    %r11, %rax
        ja      .Ltail
        movq    16(%rsp), %rsi
        leaq    (%r9,%rdx), %r10
        movq    %r8, %rax
        vpxor   %ymm0, %ymm0, %ymm0
        .p2align 4
.L4k:
        vbroadcastsd (%rax), %ymm2      # broadcast A[i][k]
        vmovupd (%r10), %ymm3           # B[k][j..j+3]
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    %r11, %r10
        addq    $8, %rax
        decq    %rsi
        jne     .L4k
        vmulpd  %ymm10, %ymm0, %ymm0
        vmovupd (%rcx,%rdx), %ymm3
        vmulpd  %ymm11, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx,%rdx)
        addq    $32, %rdx
        jmp     .L4blk

.Ltail:                                 # -------- single columns --------
        cmpq    %r11, %rdx
        jae     .Lrowend
        movq    16(%rsp), %rsi
        leaq    (%r9,%rdx), %r10        # r10 = &B[0][j]
        movq    %r8, %rax               # rax = &A[i][0]
        vpxor   %xmm0, %xmm0, %xmm0
        .p2align 4
.Ltsk:
        vmovsd  (%r10), %xmm1           # B[k][j]
        vmulsd  (%rax), %xmm1, %xmm1    #   * A[i][k]
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    %r11, %r10              # -> next row of B
        addq    $8, %rax
        decq    %rsi
        jne     .Ltsk
        vmulsd  %xmm10, %xmm0, %xmm0    # acc * alpha
        vmovsd  (%rcx,%rdx), %xmm1      # C[i][j]
        vmulsd  %xmm11, %xmm1, %xmm1    #   * beta
        vaddsd  %xmm1, %xmm0, %xmm0     # alpha*acc + beta*C
        vmovsd  %xmm0, (%rcx,%rdx)
        addq    $8, %rdx
        jmp     .Ltail

.Lrowend:
        movq    16(%rsp), %rsi          # nk
        leaq    (%r8,%rsi,8), %r8       # A -> next row
        addq    %r11, %rcx              # C -> next row
        decq    %rdi
        jne     .Lrow

        vzeroupper
        add     $32, %rsp
        ret

.Lzero:                                 # degenerate sizes: nothing to do
        ret

        .size   gemm, .-gemm
