# ---------------------------------------------------------------------------
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
#   A : ni x nk,  B : nk x nj,  C : ni x nj   (all row major)
#
#   C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * B[k][j]
#
#   The linear order of the floating point operations is exactly the same as
#   the order used by the reference double loops (the beta-scaled C[i][j] is
#   accumulated with the products for k = 0,1,...,nk-1 in that order, and the
#   product alpha*A[i][k] is rounded before it is multiplied with B[k][j]).
#
#  System-V AMD64 ABI:
#        rdi = ni,  rsi = nj,  rdx = nk,  xmm0 = alpha,  xmm1 = beta,
#        rcx = C,   r8  = A,   r9  = B
#
#  Usage: AVX/AVX2 only (no AVX-512, no FMA), no calls.
#
#  Algorithm:
#     * columns are processed in tiles of 32 (8 x ymm accumulator = 32 doubles).
#     * for a fixed column tile the C tile is loaded once, scaled by beta and
#       updated with all k-terms from registers (B is streamed, A is broadcast),
#       which keeps the arithmetic exactly in the order of the reference loops.
#     * the last < 32 columns of a row are handled with a 4-wide and a scalar
#       variant of the same kernel.
# ---------------------------------------------------------------------------
        .text
        .globl  gemm
        .type   gemm, @function

gemm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp

        movq    %rdi, %r14              # ni
        movq    %rsi, %r12              # nj
        movq    %rdx, %r13              # nk
        movq    %rcx, %rbx              # C base
        movq    %r8,  %r15              # A base
        # r9 = B base

        vmovsd   %xmm0, (%rsp)          # alpha in memory (AVX-1 broadcast form)
        vmovsd   %xmm1, 8(%rsp)         # beta
        vbroadcastsd (%rsp),  %ymm15    # ymm15 = alpha
        vbroadcastsd 8(%rsp), %ymm14    # ymm14 = beta

        xorl    %esi, %esi              # jt = 0 (first column of the tile)

# ---------------------------------------------------------------------------
#  outer loop over column tiles
# ---------------------------------------------------------------------------
.Ljloop:
        cmpq    %r12, %rsi              # jt < nj ?
        jae     .Ldone

        movq    %r12, %r10
        subq    %rsi, %r10              # t = nj - jt
        cmpq    $32, %r10
        jb      .Ltail                  # < 32 columns left -> tail kernels

        # ------------------- 32 column tile kernel -------------------
        movq    %r14, %rdi              # rows left
        movq    %r15, %r8               # &A[i][0]
        leaq    (%rbx,%rsi,8), %rcx     # &C[i][jt]

        .p2align 4
.Lrow32:
        leaq    (%r9,%rsi,8), %r11      # &B[0][jt]

        vmovupd  (%rcx),      %ymm0     # load C tile
        vmovupd  32(%rcx),    %ymm1
        vmovupd  64(%rcx),    %ymm2
        vmovupd  96(%rcx),    %ymm3
        vmovupd  128(%rcx),   %ymm4
        vmovupd  160(%rcx),   %ymm5
        vmovupd  192(%rcx),   %ymm6
        vmovupd  224(%rcx),   %ymm7

        vmulpd   %ymm0, %ymm14, %ymm0   # C *= beta
        vmulpd   %ymm1, %ymm14, %ymm1
        vmulpd   %ymm2, %ymm14, %ymm2
        vmulpd   %ymm3, %ymm14, %ymm3
        vmulpd   %ymm4, %ymm14, %ymm4
        vmulpd   %ymm5, %ymm14, %ymm5
        vmulpd   %ymm6, %ymm14, %ymm6
        vmulpd   %ymm7, %ymm14, %ymm7

        xorl    %eax, %eax              # k = 0

        .p2align 4
.Lk32:
        vbroadcastsd (%r8,%rax,8), %ymm8
        vmulpd   %ymm8, %ymm15, %ymm8    # a = alpha * A[i][k]

        vmovupd  (%r11),       %ymm9     # B[k][jt + 4*t]
        vmulpd   %ymm9, %ymm8, %ymm9
        vaddpd   %ymm9, %ymm0, %ymm0
        vmovupd  32(%r11),     %ymm9
        vmulpd   %ymm9, %ymm8, %ymm9
        vaddpd   %ymm9, %ymm1, %ymm1
        vmovupd  64(%r11),     %ymm9
        vmulpd   %ymm9, %ymm8, %ymm9
        vaddpd   %ymm9, %ymm2, %ymm2
        vmovupd  96(%r11),     %ymm9
        vmulpd   %ymm9, %ymm8, %ymm9
        vaddpd   %ymm9, %ymm3, %ymm3
        vmovupd  128(%r11),    %ymm9
        vmulpd   %ymm9, %ymm8, %ymm9
        vaddpd   %ymm9, %ymm4, %ymm4
        vmovupd  160(%r11),    %ymm9
        vmulpd   %ymm9, %ymm8, %ymm9
        vaddpd   %ymm9, %ymm5, %ymm5
        vmovupd  192(%r11),    %ymm9
        vmulpd   %ymm9, %ymm8, %ymm9
        vaddpd   %ymm9, %ymm6, %ymm6
        vmovupd  224(%r11),    %ymm9
        vmulpd   %ymm9, %ymm8, %ymm9
        vaddpd   %ymm9, %ymm7, %ymm7

        leaq    (%r11,%r12,8), %r11     # next row of B
        addq    $1, %rax
        cmpq    %r13, %rax
        jb      .Lk32

        vmovupd  %ymm0,   (%rcx)        # store result tile
        vmovupd  %ymm1, 32(%rcx)
        vmovupd  %ymm2, 64(%rcx)
        vmovupd  %ymm3, 96(%rcx)
        vmovupd  %ymm4, 128(%rcx)
        vmovupd  %ymm5, 160(%rcx)
        vmovupd  %ymm6, 192(%rcx)
        vmovupd  %ymm7, 224(%rcx)

        leaq    (%r8,%r13,8), %r8       # next row of A
        leaq    (%rcx,%r12,8), %rcx     # next row of C
        decq    %rdi
        jnz     .Lrow32

        addq    $32, %rsi               # next column tile
        jmp     .Ljloop

# ---------------------------------------------------------------------------
#  tail: fewer than 32 columns are left (t = nj - jt = 1..31)
#    %r10 = t,  %rsi = jt
#    -> n4 = t/4 four-wide chunks, then t%4 scalar columns
# ---------------------------------------------------------------------------
.Ltail:
        movq    %r10, %rdx
        shrq    $2, %rdx                # n4 = t / 4
        leaq    (%r9,%rsi,8), %r10      # &B[0][jt]   (column base)
        leaq    (%rbx,%rsi,8), %rsi     # &C[0][jt]   (column base)
        xorl    %eax, %eax              # chunk counter = 0
        testq   %rdx, %rdx
        je      .Ltail_scalar

        # ------------------ 4 column chunk kernel ------------------
        .p2align 4
.Lchunk4:
        movq    %rsi, %rcx              # &C[0][col] of this chunk
        movq    %r15, %r8               # &A[0][0]
        movq    %r14, %rdi              # rows
        .p2align 4
.Lrow4:
        vmovupd  (%rcx), %ymm0
        vmulpd   %ymm0, %ymm14, %ymm0   # * beta
        movq     %r10, %r11             # &B[0][col]
        xorl     %ebp, %ebp             # k = 0
        .p2align 4
.Lk4:
        vbroadcastsd (%r8,%rbp,8), %ymm8
        vmulpd   %ymm8, %ymm15, %ymm8   # a = alpha * A[i][k]
        vmovupd  (%r11), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm9
        vaddpd   %ymm9, %ymm0, %ymm0
        leaq    (%r11,%r12,8), %r11
        addq    $1, %rbp
        cmpq    %r13, %rbp
        jb      .Lk4

        vmovupd  %ymm0, (%rcx)           # store 4 results
        leaq    (%r8,%r13,8), %r8        # next A row
        leaq    (%rcx,%r12,8), %rcx      # next C row
        decq    %rdi
        jnz     .Lrow4

        addq    $32, %rsi                # next 4 column chunk
        addq    $32, %r10
        addq    $1, %rax
        cmpq    %rdx, %rax
        jb      .Lchunk4
        # everything below handles the 0..3 scalar columns

# ---------------------------------------------------------------------------
#  scalar column kernel (also used when no 4-wide chunk is possible)
#    %rsi = &C[0][col] of the first scalar column
#    %r10 = &B[0][col] of the first scalar column
# ---------------------------------------------------------------------------
.Ltail_scalar:
        movq    %r10, %rdx              # B column pointer
        leaq    (%rbx,%r12,8), %rdi     # one past &C[0][nj-1] (row 0)
        .p2align 4
.Lcol1:
        movq    %rsi, %rcx              # &C[0][col]
        movq    %r15, %r8               # &A[0][0]
        movq    %r14, %rax              # rows
        .p2align 4
.Lrow1:
        vmovsd   (%rcx), %xmm0
        vmulsd   %xmm14, %xmm0, %xmm0   # C *= beta
        movq     %rdx, %r11             # &B[0][col]
        xorl     %ebp, %ebp             # k = 0
        .p2align 4
.Lk1:
        vmulsd   (%r8,%rbp,8), %xmm15, %xmm2   # alpha * A[i][k]
        vmulsd   (%r11), %xmm2, %xmm2          # * B[k][j]
        vaddsd   %xmm2, %xmm0, %xmm0
        leaq    (%r11,%r12,8), %r11
        addq    $1, %rbp
        cmpq    %r13, %rbp
        jb      .Lk1

        vmovsd   %xmm0, (%rcx)
        leaq    (%r8,%r13,8), %r8       # next A row
        leaq    (%rcx,%r12,8), %rcx     # next C row
        decq    %rax
        jnz     .Lrow1

        addq    $8, %rsi                # next scalar column
        addq    $8, %rdx
        cmpq    %rdi, %rsi
        jb      .Lcol1

# ---------------------------------------------------------------------------
.Ldone:
        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemm, .-gemm
        .section .note.GNU-stack,"",@progbits
