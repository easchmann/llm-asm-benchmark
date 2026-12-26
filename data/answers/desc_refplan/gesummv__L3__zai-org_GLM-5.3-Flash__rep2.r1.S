# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
# Computes y = alpha*(A*x) + beta*(B*x); tmp[i] holds A-row partial sums.
# System V AMD64: n=%rdi, alpha=%xmm0, beta=%xmm1, A=%rsi, B=%rdx,
#                 tmp=%rcx, x=%r8, y=%r9

    .text
    .globl gesummv
gesummv:
    # %rax = n & -4  (number of columns processed by the vector loop)
    mov     %rdi, %rax
    and     $-4, %rax

    xor     %r10d, %r10d        # i = 0

.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     # A-row accumulator
    vxorpd  %ymm3, %ymm3, %ymm3     # B-row accumulator

    # ---- vector part: j = 0 .. rax step 4 ----
    xor     %r11d, %r11d
.Lvec:
    cmp     %rax, %r11
    jae     .Lscalar
    vmovupd (%r8, %r11, 8), %ymm4           # x[j..j+3]
    vmulpd  (%rsi, %r11, 8), %ymm4, %ymm5   # A row * x
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx, %r11, 8), %ymm4, %ymm5   # B row * x
    vaddpd  %ymm5, %ymm3, %ymm3
    add     $4, %r11
    jmp     .Lvec

    # ---- scalar part: j = rax .. n-1 ----
.Lscalar:
    cmp     %rdi, %r11
    jae     .Lstore
    vmovsd  (%r8, %r11, 8), %xmm4           # x[j]
    vmulsd  (%rsi, %r11, 8), %xmm4, %xmm5   # x[j] * A[i][j]
    vmulsd  (%rdx, %r11, 8), %xmm4, %xmm4   # x[j] * B[i][j]
    vaddsd  %xmm5, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm3, %xmm3
    inc     %r11
    jmp     .Lscalar

    # ---- reduce 4-lane accumulators to scalars ----
.Lstore:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2         # add high pair of lanes
    vhaddpd %xmm2, %xmm2, %xmm2         # add remaining two lanes
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

    vmovsd  %xmm2, (%rcx)               # tmp[i] = A-sum

    vmulsd  %xmm2, %xmm0, %xmm4         # alpha * A-sum
    vmulsd  %xmm3, %xmm1, %xmm5         # beta  * B-sum
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9)                # y[i]

    add     $8, %rcx                    # advance tmp
    add     $8, %r9                     # advance y
    mov     %rdi, %r11
    shl     $3, %r11
    add     %r11, %rsi                  # advance A row pointer by 8*n
    add     %r11, %rdx                  # advance B row pointer by 8*n

    inc     %r10
    cmp     %rdi, %r10
    jb      .Lrow

    vzeroupper
    ret
