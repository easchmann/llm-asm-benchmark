# =============================================================================
#  void mm3(long ni, long nj, long nk, long nl, long nm,
#           double *E, const double *A, const double *B,
#           double *F, const double *C, const double *D, double *G);
#
#      E[ni x nj] <- A[ni x nk] * B[nk x nj]
#      F[nj x nl] <- C[nj x nm] * D[nm x nl]
#      G[ni x nl] <- E[ni x nj] * F[nj x nl]
#
#  All matrices row-major, all dimensions >= 1.  AVX (VEX) only:
#  no FMA, no AVX-512.  Leaf routine, no calls.
#
#  Kernel strategy: for every output row, sweep the right-hand operand row
#  by row and accumulate k-summations of W-wide column blocks directly in
#  vector registers (W = 32/16/8/4 depending on remaining width, scalar for
#  the tail).  One output pass per row: no read-modify-write of the output.
# =============================================================================

    .text
    .globl  mm3
    .type   mm3, @function
    .p2align 4

# ---------------------------------------------------------------------------
# GEMM_KERNEL: Out = X * Y   (Out: M x N, X: M x K, Y: K x N, row-major)
#
#   entry:  rdi = Out, rsi = X, rdx = Y, rcx = M, r8 = N, r9 = K
#
#   stack scratch: 48(%rsp) = current &Y[k][col]
#                  56(%rsp) = 8*N (byte length of one Y / Out row)
#                  64(%rsp) = K
#
#   nomenclature (row-major): Out[i][j] = sum_k X[i][k]*Y[k][j]
#     X row start  : rsi            (advanced by 8*K once per i)
#     X element k  : (%rsi, k*8)    -> running pointer rax
#     Y element    : Ybase + j*8 + k*8*N -> running pointer r10 (col base in slot)
#     Out element  : running pointer r11 (advances 8*N per row)
#
#   clobbers:   rax rcx rdx rsi rdi r8 r8-counter r9 r10 r11, ymm0-ymm15
#   preserves:  rbx rbp r12 r13 r14 r15
# ---------------------------------------------------------------------------
.macro GEMM_KERNEL
    movq    %r9, 64(%rsp)               # K
    movq    %r8, %rax
    shlq    $3, %rax
    movq    %rax, 56(%rsp)              # 8*N
    movq    %rdx, 48(%rsp)              # &Y[0][0]
    movq    %rdi, %r11                  # current output pointer
    testq   %rcx, %rcx
    jz      .Ldone_\@                   # M == 0 -> nothing to do

.Lrow_\@:
    movq    %r8, %r9                    # columns left in this output row
.Lchunk_\@:
    cmpq    $32, %r9
    jae     .Lw32_\@
    cmpq    $16, %r9
    jae     .Lw16_\@
    cmpq    $8, %r9
    jae     .Lw8_\@
    cmpq    $4, %r9
    jae     .Lw4_\@
    testq   %r9, %r9
    jz      .Lrowend_\@                 # row finished

    # ---------------------- scalar tail: 1..3 columns ----------------------
.Lsca_\@:
    movq    48(%rsp), %r10              # &Y[k][col]
    movq    64(%rsp), %rdi              # k counter
    xorl    %eax, %eax
    vxorpd  %xmm0, %xmm0, %xmm0
    testq   %rdi, %rdi
    jz      .Lsst_\@                    # K == 0 -> result is 0
    .p2align 4
.Lsk_\@:
    vmovsd  (%r10), %xmm1
    vmulsd  (%rsi,%rax), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    56(%rsp), %r10
    addq    $8, %rax
    decq    %rdi
    jnz     .Lsk_\@
.Lsst_\@:
    vmovsd  %xmm0, (%r11)
    addq    $8, %r11
    addq    $8, 48(%rsp)
    decq    %r9
    jnz     .Lsca_\@
    jmp     .Lrowend_\@

    # ------------------ 32 columns, 8 independent accumulators -------------
    .p2align 5
.Lw32_\@:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    movq    %rsi, %rax                  # &X[i][0]
    movq    48(%rsp), %r10              # &Y[k][col]
    movq    64(%rsp), %rdi              # k counter
    testq   %rdi, %rdi
    jz      .Lst32_\@
    .p2align 4
.Lk32_\@:
    vbroadcastsd (%rax), %ymm8
    vmulpd    (%r10),    %ymm8, %ymm9
    vaddpd    %ymm9, %ymm0, %ymm0
    vmulpd    32(%r10),  %ymm8, %ymm9
    vaddpd    %ymm9, %ymm1, %ymm1
    vmulpd    64(%r10),  %ymm8, %ymm9
    vaddpd    %ymm9, %ymm2, %ymm2
    vmulpd    96(%r10),  %ymm8, %ymm9
    vaddpd    %ymm9, %ymm3, %ymm3
    vmulpd    128(%r10), %ymm8, %ymm9
    vaddpd    %ymm9, %ymm4, %ymm4
    vmulpd    160(%r10), %ymm8, %ymm9
    vaddpd    %ymm9, %ymm5, %ymm5
    vmulpd    192(%r10), %ymm8, %ymm9
    vaddpd    %ymm9, %ymm6, %ymm6
    vmulpd    224(%r10), %ymm8, %ymm9
    vaddpd    %ymm9, %ymm7, %ymm7
    addq    56(%rsp), %r10
    addq    $8, %rax
    decq    %rdi
    jnz     .Lk32_\@
.Lst32_\@:
    vmovupd %ymm0,    (%r11)
    vmovupd %ymm1,  32(%r11)
    vmovupd %ymm2,  64(%r11)
    vmovupd %ymm3,  96(%r11)
    vmovupd %ymm4, 128(%r11)
    vmovupd %ymm5, 160(%r11)
    vmovupd %ymm6, 192(%r11)
    vmovupd %ymm7, 224(%r11)
    addq    $256, %r11
    addq    $256, 48(%rsp)
    subq    $32, %r9
    jmp     .Lchunk_\@

    # ------------------ 16 columns, 4 independent accumulators -------------
    .p2align 5
.Lw16_\@:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    movq    %rsi, %rax
    movq    48(%rsp), %r10
    movq    64(%rsp), %rdi
    testq   %rdi, %rdi
    jz      .Lst16_\@
    .p2align 4
.Lk16_\@:
    vbroadcastsd (%rax), %ymm4
    vmulpd    (%r10),   %ymm4, %ymm5
    vaddpd    %ymm5, %ymm0, %ymm0
    vmulpd    32(%r10), %ymm4, %ymm5
    vaddpd    %ymm5, %ymm1, %ymm1
    vmulpd    64(%r10), %ymm4, %ymm5
    vaddpd    %ymm5, %ymm2, %ymm2
    vmulpd    96(%r10), %ymm4, %ymm5
    vaddpd    %ymm5, %ymm3, %ymm3
    addq    56(%rsp), %r10
    addq    $8, %rax
    decq    %rdi
    jnz     .Lk16_\@
.Lst16_\@:
    vmovupd %ymm0,   (%r11)
    vmovupd %ymm1, 32(%r11)
    vmovupd %ymm2, 64(%r11)
    vmovupd %ymm3, 96(%r11)
    addq    $128, %r11
    addq    $128, 48(%rsp)
    subq    $16, %r9
    jmp     .Lchunk_\@

    # ------------------ 8 columns, 2 independent accumulators --------------
    .p2align 5
.Lw8_\@:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    movq    %rsi, %rax
    movq    48(%rsp), %r10
    movq    64(%rsp), %rdi
    testq   %rdi, %rdi
    jz      .Lst8_\@
    .p2align 4
.Lk8_\@:
    vbroadcastsd (%rax), %ymm4
    vmulpd    (%r10),   %ymm4, %ymm5
    vaddpd    %ymm5, %ymm0, %ymm0
    vmulpd    32(%r10), %ymm4, %ymm5
    vaddpd    %ymm5, %ymm1, %ymm1
    addq    56(%rsp), %r10
    addq    $8, %rax
    decq    %rdi
    jnz     .Lk8_\@
.Lst8_\@:
    vmovupd %ymm0,   (%r11)
    vmovupd %ymm1, 32(%r11)
    addq    $64, %r11
    addq    $64, 48(%rsp)
    subq    $8, %r9
    jmp     .Lchunk_\@

    # ------------------ 4 columns, 1 accumulator ---------------------------
    .p2align 5
.Lw4_\@:
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rsi, %rax
    movq    48(%rsp), %r10
    movq    64(%rsp), %rdi
    testq   %rdi, %rdi
    jz      .Lst4_\@
    .p2align 4
.Lk4_\@:
    vbroadcastsd (%rax), %ymm4
    vmulpd    (%r10),   %ymm4, %ymm5
    vaddpd    %ymm5, %ymm0, %ymm0
    addq    56(%rsp), %r10
    addq    $8, %rax
    decq    %rdi
    jnz     .Lk4_\@
.Lst4_\@:
    vmovupd %ymm0, (%r11)
    addq    $32, %r11
    addq    $32, 48(%rsp)
    subq    $4, %r9
    jmp     .Lchunk_\@

.Lrowend_\@:
    decq    %rcx
    jz      .Ldone_\@
    movq    64(%rsp), %rax
    shlq    $3, %rax
    addq    %rax, %rsi                  # advance to the next X row
    movq    %rdx, 48(%rsp)              # restart Y at column 0
    jmp     .Lrow_\@
.Ldone_\@:
.endm

# ---------------------------------------------------------------------------
#   ni -> rdi    nj -> rsi    nk -> rdx    nl -> rcx    nm -> r8    E -> r9
#   stack args (7th..12th): A, B, F, C, D, G
# ---------------------------------------------------------------------------
mm3:
    endbr64
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $72, %rsp                   # 16-byte aligned frame

    # keep the six register arguments in callee-saved registers
    movq    %rdi, %rbx                  # ni
    movq    %rsi, %rbp                  # nj
    movq    %rdx, %r12                  # nk
    movq    %rcx, %r13                  # nl
    movq    %r8,  %r14                  # nm
    movq    %r9,  %r15                  # E

    # copy the six stack arguments into the frame
    # (rsp moved by 48 bytes of saves + 72 bytes of frame)
    movq    128(%rsp), %rax
    movq    %rax, 0(%rsp)               # A
    movq    136(%rsp), %rax
    movq    %rax, 8(%rsp)               # B
    movq    144(%rsp), %rax
    movq    %rax, 16(%rsp)              # F
    movq    152(%rsp), %rax
    movq    %rax, 24(%rsp)              # C
    movq    160(%rsp), %rax
    movq    %rax, 32(%rsp)              # D
    movq    168(%rsp), %rax
    movq    %rax, 40(%rsp)              # G

    # ---- E = A * B  (M=ni, N=nj, K=nk) -------------------------------------
    movq    %r15, %rdi
    movq    0(%rsp), %rsi
    movq    8(%rsp), %rdx
    movq    %rbx, %rcx
    movq    %rbp, %r8
    movq    %r12, %r9
    GEMM_KERNEL

    # ---- F = C * D  (M=nj, N=nl, K=nm) -------------------------------------
    movq    16(%rsp), %rdi
    movq    24(%rsp), %rsi
    movq    32(%rsp), %rdx
    movq    %rbp, %rcx
    movq    %r13, %r8
    movq    %r14, %r9
    GEMM_KERNEL

    # ---- G = E * F  (M=ni, N=nl, K=nj) -------------------------------------
    movq    40(%rsp), %rdi
    movq    %r15, %rsi
    movq    16(%rsp), %rdx
    movq    %rbx, %rcx
    movq    %r13, %r8
    movq    %rbp, %r9
    GEMM_KERNEL

    vzeroupper
    addq    $72, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
