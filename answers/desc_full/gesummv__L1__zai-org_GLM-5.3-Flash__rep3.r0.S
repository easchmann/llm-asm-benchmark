# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# System V AMD64:
#   %rdi = n          %xmm0 = alpha
#   %rdx = A          %xmm1 = beta
#   %rcx = B          8(%rsp) = y (7th stack argument)
#   %r8  = tmp
#   %r9  = x
#
# Register usage:
#   %r11 - row counter (i)
#   %rax - n - 4 (vector loop bound)
#   %rsi - column index (j); after the inner loops it equals n
#   %rdx - pointer to current row of A (advanced by n*8 each row)
#   %rcx - pointer to current row of B
#   %r8  - pointer to tmp[i]
#   %r10 - pointer to y[i]
#   %ymm2/%ymm3 - vector accumulators for A*x and B*x dot products
#   %xmm5/%xmm6 - scalar accumulators for the remainder elements
#   %xmm4/%xmm7 - scratch
#   %xmm0 (alpha) and %xmm1 (beta) are preserved throughout.
#
# No AVX-512, no FMA, no calls. AVX (256-bit) for the main loop,
# AVX/VEX scalar ops for the tail elements.

    .text
    .globl gesummv
    .p2align 4
gesummv:
    movq    8(%rsp), %r10          # y = stack argument
    movq    %rdi, %r11             # row counter i = n
    leaq    -4(%rdi), %rax         # n - 4

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2    # vector acc for sum(A[i][j]*x[j])
    vxorpd  %ymm3, %ymm3, %ymm3    # vector acc for sum(B[i][j]*x[j])
    vxorpd  %xmm5, %xmm5, %xmm5    # scalar acc (remainder), A part
    vxorpd  %xmm6, %xmm6, %xmm6    # scalar acc (remainder), B part
    xorl    %esi, %esi             # j = 0

    # --- 4-wide vectorized part: j in [0, n-4] ---
.Lvec4:
    cmpq    %rax, %rsi
    jg      .Lscalar
    vmovupd (%rdx,%rsi,8), %ymm4
    vmulpd  (%r9,%rsi,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd (%rcx,%rsi,8), %ymm4
    vmulpd  (%r9,%rsi,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $4, %rsi
    jmp     .Lvec4

    # --- scalar tail: j in [n & ~3, n) ---
.Lscalar:
    cmpq    %rdi, %rsi
    jge     .Lcombine
    vmovsd  (%rdx,%rsi,8), %xmm4
    vmulsd  (%r9,%rsi,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  (%rcx,%rsi,8), %xmm4
    vmulsd  (%r9,%rsi,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm6, %xmm6
    incq    %rsi
    jmp     .Lscalar

    # --- horizontal reductions and final combination ---
.Lcombine:
    # tmpdot = hsum(ymm2) + xmm5
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm2, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8)           # tmp[i] = sum A[i][j]*x[j]
    # ydot = hsum(ymm3) + xmm6
    vextractf128 $1, %ymm3, %xmm7
    vaddpd  %xmm3, %xmm7, %xmm7
    vhaddpd %xmm7, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    # y[i] = alpha * tmpdot + beta * ydot
    vmulsd  %xmm1, %xmm7, %xmm7    # beta * ydot
    vmulsd  %xmm0, %xmm4, %xmm4    # alpha * tmpdot
    vaddsd  %xmm7, %xmm4, %xmm4
    vmovsd  %xmm4, (%r10)          # y[i]

    # advance row pointers (rsi == n here) and output pointers
    leaq    (%rdx,%rsi,8), %rdx
    leaq    (%rcx,%rsi,8), %rcx
    addq    $8, %r8
    addq    $8, %r10
    decq    %r11
    jnz     .Lrow_loop
    ret
