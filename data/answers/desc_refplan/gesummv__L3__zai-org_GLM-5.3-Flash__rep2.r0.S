# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
# Computes y = alpha*(A*x) + beta*(B*x); tmp[i] holds A-row partial sums.
# System V AMD64: n=rdi, alpha=xmm0, beta=xmm1, A=rsi, B=rdx,
#                 tmp=rcx, x=r8, y=r9

    .text
    .globl gesummv
gesummv:
    # rax = n & -4  (number of columns processed by the vector loop)
    mov     rax, rdi
    and     rax, -4

    xor     r10d, r10d          # i = 0

.Lrow:
    vxorpd  ymm2, ymm2, ymm2    # A-row accumulator
    vxorpd  ymm3, ymm3, ymm3    # B-row accumulator

    # ---- vector part: j = 0 .. rax step 4 ----
    xor     r11d, r11d
.Lvec:
    cmp     r11, rax
    jae     .Lscalar
    vmovupd ymm4, [r8 + r11*8]          # x[j..j+3]
    vmulpd  ymm5, ymm4, [rsi + r11*8]   # A row * x
    vaddpd  ymm2, ymm2, ymm5
    vmulpd  ymm5, ymm4, [rdx + r11*8]   # B row * x
    vaddpd  ymm3, ymm3, ymm5
    add     r11, 4
    jmp     .Lvec

    # ---- scalar part: j = rax .. n-1 ----
.Lscalar:
    cmp     r11, rdi
    jae     .Lstore
    vmovsd  xmm4, [r8 + r11*8]          # x[j]
    vmulsd  xmm5, xmm4, [rdx + r11*8]   # x[j] * B[i][j]
    vmulsd  xmm4, xmm4, [rsi + r11*8]   # x[j] * A[i][j]
    vaddsd  xmm2, xmm2, xmm4
    vaddsd  xmm3, xmm3, xmm5
    inc     r11
    jmp     .Lscalar

    # ---- reduce 4-lane accumulators to scalars ----
.Lstore:
    vextractf128 xmm4, ymm2, 1
    vaddpd  xmm2, xmm2, xmm4            # add high pair of lanes
    vhaddpd xmm2, xmm2, xmm2            # add remaining two lanes
    vextractf128 xmm4, ymm3, 1
    vaddpd  xmm3, xmm3, xmm4
    vhaddpd xmm3, xmm3, xmm3

    vmovsd  [rcx], xmm2                 # tmp[i] = A-sum

    vmulsd  xmm4, xmm0, xmm2            # alpha * A-sum
    vmulsd  xmm5, xmm1, xmm3            # beta  * B-sum
    vaddsd  xmm4, xmm4, xmm5
    vmovsd  [r9], xmm4                  # y[i]

    add     rcx, 8                      # advance tmp
    add     r9, 8                       # advance y
    mov     r11, rdi
    shl     r11, 3
    add     rsi, r11                    # advance A row pointer by 8*n
    add     rdx, r11                    # advance B row pointer by 8*n

    inc     r10
    cmp     r10, rdi
    jb      .Lrow

    vzeroupper
    ret
