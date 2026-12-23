# =============================================================================
# void trmm(long m, long n, double alpha, const double *A, double *B)
#
#   Computes   B  <-  alpha * (A^T * B)
#
#   A is m x m, unit lower triangular, row-major.  Its diagonal is 1 and only
#   the strict lower-triangle entries A[k][i] (k > i) are ever read.
#   B is m x n row-major and is overwritten in place.
#
#   Since (A^T)[i][k] = A[k][i] and A[k][i] is used only for k >= i, row i of
#   the product is
#
#       Bnew[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
#
#   (the unit diagonal contributes B[i][j] itself).  Rows may be computed in
#   place in increasing order of i: row i only reads rows k > i, which still
#   hold their original values.
#
#   NOTE: alpha is kept in %ymm15 (all lanes).  The scalar tail must NOT use
#   %xmm0 for alpha, because the vector blocks load their accumulators into
#   %ymm0..%ymm3 and thereby destroy %xmm0 (it is the low half of %ymm0).
#
#  GNU assembler (AT&T syntax), x86-64 Linux, System V ABI.
#   Instruction set: SSE2 / AVX / AVX2 only (no AVX-512, no FMA).
# =============================================================================
        .text
        .globl  trmm
        .type   trmm, @function
        .p2align 5
trmm:
        pushq   %rbp                    # save callee-saved registers
        pushq   %r15
        pushq   %r14
        pushq   %r13
        pushq   %r12

        # entry: %rdi = m, %rsi = n, %xmm0 = alpha, %rdx = A, %rcx = B
        vbroadcastsd %xmm0, %ymm15      # %ymm15 = alpha in every lane (kept intact)

        movq    %rsi, %rbp
        shlq    $3, %rbp                # %rbp = 8*n : bytes per row of B
        movq    %rdi, %r8
        shlq    $3, %r8                 # %r8  = 8*m : stride A(k,i) -> A(k+1,i)

        leaq    (%rcx,%rbp), %r14       # %r14 = &B[1][0]      (valid for i = 0)
        leaq    (%rdx,%r8), %r13        # %r13 = &A[1][0] = &A[i+1][i], i = 0
        movq    %rdi, %rsi
        decq    %rsi                    # %rsi = number of rows below row i
        xorl    %r12d, %r12d            # %r12 = i (current row)

        # ----------------------------------------------------------------
        # per row i:  %r13 = &A[i+1][i], %r14 = &B[i+1][0],
        #             %r15 = &B[i][0],   %rsi = rows below i,
        #             %r9  = byte offset of the current column block
        # ----------------------------------------------------------------
        .p2align 4
.Lrow:
        movq    %r14, %r15
        subq    %rbp, %r15              # %r15 = &B[i][0]
        xorl    %r9d, %r9d              # column byte offset = 0

.L16:                                   # ---------- 16-column blocks ----------
        leaq    128(%r9), %rax
        cmpq    %rbp, %rax
        ja      .L4
        vmovupd (%r15,%r9), %ymm0       # acc0 = B[i][j .. j+3]
        vmovupd 32(%r15,%r9), %ymm1
        vmovupd 64(%r15,%r9), %ymm2
        vmovupd 96(%r15,%r9), %ymm3
        movq    %r13, %r10              # %r10 = &A[i+1][i]
        leaq    (%r14,%r9), %r11        # %r11 = &B[i+1][j]
        movq    %rsi, %rax              # inner loop counter
        testq   %rax, %rax
        je      .L16scale
        .p2align 5
.L16k:
        vbroadcastsd (%r10), %ymm4      # %ymm4 = A[k][i]
        vmulpd  (%r11), %ymm4, %ymm5    # A[k][i] * B[k][j .. j+3]
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  32(%r11), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmulpd  64(%r11), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmulpd  96(%r11), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    %r8, %r10               # advance to A[k+1][i]
        addq    %rbp, %r11              # advance to &B[k+1][j]
        decq    %rax
        jne     .L16k
.L16scale:
        vmulpd  %ymm15, %ymm0, %ymm0    # scale accumulators by alpha
        vmulpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm3, %ymm3
        vmovupd %ymm0, (%r15,%r9)
        vmovupd %ymm1, 32(%r15,%r9)
        vmovupd %ymm2, 64(%r15,%r9)
        vmovupd %ymm3, 96(%r15,%r9)
        addq    $128, %r9
        jmp     .L16

.L4:                                    # ---------- 4-column blocks -----------
        leaq    32(%r9), %rax
        cmpq    %rbp, %rax
        ja      .Lscalar
        vmovupd (%r15,%r9), %ymm0
        movq    %r13, %r10
        leaq    (%r14,%r9), %r11
        movq    %rsi, %rax
        testq   %rax, %rax
        je      .L4scale
        .p2align 5
.L4k:
        vbroadcastsd (%r10), %ymm4
        vmulpd  (%r11), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq    %r8, %r10
        addq    %rbp, %r11
        decq    %rax
        jne     .L4k
.L4scale:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r15,%r9)
        addq    $32, %r9
        jmp     .L4

.Lscalar:                               # ---------- remaining columns ---------
        cmpq    %rbp, %r9
        jae     .Lrowend
        vmovsd  (%r15,%r9), %xmm1       # %xmm1 = B[i][j]
        movq    %r13, %r10
        leaq    (%r14,%r9), %r11
        movq    %rsi, %rax
        testq   %rax, %rax
        je      .Lscscale
.Lsck:
        vmovsd  (%r10), %xmm2           # %xmm2 = A[k][i]
        vmulsd  (%r11), %xmm2, %xmm3    # A[k][i] * B[k][j]
        vaddsd  %xmm3, %xmm1, %xmm1
        addq    %r8, %r10
        addq    %rbp, %r11
        decq    %rax
        jne     .Lsck
.Lscscale:
        vmulsd  %xmm15, %xmm1, %xmm1    # multiply by alpha (from %ymm15 low lane;
                                        # %xmm0 was clobbered by the ymm loads)
        vmovsd  %xmm1, (%r15,%r9)
        addq    $8, %r9
        jmp     .Lscalar

.Lrowend:
        leaq    8(%r13,%r8), %r13       # next row: &A[i+2][i+1]
        addq    %rbp, %r14              # next row: &B[i+2][0]
        incq    %r12                    # ++i
        decq    %rsi                    # one fewer row below
        cmpq    %rdi, %r12
        jb      .Lrow

        vzeroupper
        popq    %r12
        popq    %r13
        popq    %r14
        popq    %r15
        popq    %rbp
        ret

        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
