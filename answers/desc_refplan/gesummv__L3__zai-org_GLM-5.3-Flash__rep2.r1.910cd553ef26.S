# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# Computes y = alpha*(A*x) + beta*(B*x); tmp[i] holds the unscaled A-row sums.
# A and B are n x n row-major matrices. Uses AVX (256-bit) with a scalar tail.
#
# System V register map (arrival):
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
#   rcx = tmp, r8 = x, r9 = y
#
# Working registers (all caller-saved, nothing is saved):
#   rdi = n (unchanged)      rax = n & -4 (vectorized column count)
#   rsi = current A row ptr  rdx = current B row ptr
#   r10 = row index i        r11 = column index j
#   ymm2/ymm3 = A/B partial sums, ymm4/ymm5/ymm6 temporaries
#   xmm0/xmm1 kept intact until the final scaling

    .text
    .globl gesummv

gesummv:
    movq    %rdi, %rax
    andq    $-4, %rax               # number of columns handled by vector loop
    xorq    %r10, %r10              # i = 0

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2     # A-row accumulator
    vxorpd  %ymm3, %ymm3, %ymm3     # B-row accumulator
    xorq    %r11, %r11              # j = 0
    testq   %rax, %rax
    je      .Lreduce

.Lvec_loop:
    vmovupd (%r8,%r11,8), %ymm4     # x[j..j+3]
    vmovupd (%rsi,%r11,8), %ymm5    # A[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovupd (%rdx,%r11,8), %ymm6    # B[i][j..j+3]
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .Lvec_loop

.Lreduce:
    # horizontal sum of ymm2 -> xmm2 (only low 64 bits meaningful)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2     # (a0+a2, a1+a3)
    vunpckhpd %xmm2, %xmm2, %xmm5   # (a1+a3, a1+a3)
    vaddsd  %xmm5, %xmm2, %xmm2     # a0+a1+a2+a3
    # horizontal sum of ymm3 -> xmm3 (only low 64 bits meaningful)
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    # scalar tail: columns j = rax .. n-1
    cmpq    %rdi, %r11
    jae     .Lstore
.Ltail_loop:
    vmovsd  (%rsi,%r11,8), %xmm4    # A[i][j]
    vmulsd  (%r8,%r11,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  (%rdx,%r11,8), %xmm5    # B[i][j]
    vmulsd  (%r8,%r11,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    incq    %r11
    cmpq    %rdi, %r11
    jb      .Ltail_loop

.Lstore:
    vmovsd  %xmm2, (%rcx,%r10,8)    # tmp[i] = A-sum (unscaled)
    vmulsd  %xmm2, %xmm0, %xmm2     # alpha * A-sum
    vmulsd  %xmm3, %xmm1, %xmm4     # beta * B-sum
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)     # y[i]

    leaq    (%rsi,%rdi,8), %rsi     # advance A row pointer by 8*n bytes
    leaq    (%rdx,%rdi,8), %rdx     # advance B row pointer by 8*n bytes
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    ret
