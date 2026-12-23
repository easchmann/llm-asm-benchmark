# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# Computes y = alpha*(A*x) + beta*(B*x); tmp[i] holds the unscaled A-row sums.
# A and B are n x n row-major matrices. Uses AVX (256-bit) with a scalar tail.

    .text
    .globl gesummv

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

gesummv:
    mov     rax, rdi
    and     rax, -4                  # number of columns handled by vector loop
    xor     r10, r10                 # i = 0

.Lrow_loop:
    vxorpd  ymm2, ymm2, ymm2         # A-row accumulator
    vxorpd  ymm3, ymm3, ymm3         # B-row accumulator
    xor     r11, r11                 # j = 0
    test    rax, rax
    je      .Lreduce

.Lvec_loop:
    vmovupd ymm4, [r8 + r11*8]       # x[j..j+3]
    vmovupd ymm5, [rsi + r11*8]      # A[i][j..j+3]
    vmulpd  ymm5, ymm5, ymm4
    vaddpd  ymm2, ymm2, ymm5
    vmovupd ymm6, [rdx + r11*8]      # B[i][j..j+3]
    vmulpd  ymm6, ymm6, ymm4
    vaddpd  ymm3, ymm3, ymm6
    add     r11, 4
    cmp     r11, rax
    jb      .Lvec_loop

.Lreduce:
    # horizontal sum of ymm2 -> xmm2 (only low 64 bits meaningful)
    vextractf128 xmm4, ymm2, 1
    vaddpd  xmm2, xmm2, xmm4         # (a0+a2, a1+a3)
    vunpckhpd xmm5, xmm2, xmm2       # (a1+a3, a1+a3)
    vaddsd  xmm2, xmm2, xmm5         # a0+a1+a2+a3
    # horizontal sum of ymm3 -> xmm3 (only low 64 bits meaningful)
    vextractf128 xmm4, ymm3, 1
    vaddpd  xmm3, xmm3, xmm4
    vunpckhpd xmm5, xmm3, xmm3
    vaddsd  xmm3, xmm3, xmm5

    # scalar tail: columns j = rax .. n-1
    cmp     r11, rdi
    jae     .Lstore
.Ltail_loop:
    vmovsd  xmm4, [rsi + r11*8]      # A[i][j]
    vmulsd  xmm4, xmm4, [r8 + r11*8]
    vaddsd  xmm2, xmm2, xmm4
    vmovsd  xmm5, [rdx + r11*8]      # B[i][j]
    vmulsd  xmm5, xmm5, [r8 + r11*8]
    vaddsd  xmm3, xmm3, xmm5
    inc     r11
    cmp     r11, rdi
    jb      .Ltail_loop

.Lstore:
    vmovsd  [rcx + r10*8], xmm2      # tmp[i] = A-sum (unscaled)
    vmulsd  xmm2, xmm0, xmm2         # alpha * A-sum
    vmulsd  xmm4, xmm1, xmm3         # beta * B-sum
    vaddsd  xmm2, xmm2, xmm4
    vmovsd  [r9 + r10*8], xmm2       # y[i]

    lea     rsi, [rsi + rdi*8]       # advance A row pointer by 8*n bytes
    lea     rdx, [rdx + rdi*8]       # advance B row pointer by 8*n bytes
    inc     r10
    cmp     r10, rdi
    jb      .Lrow_loop

    vzeroupper
    ret
