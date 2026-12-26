# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes  y[i] = sum_{j<=i} L[i*n+j] * x[j]  (lower triangular, row-major).
#
# System V AMD64: n -> %rdi, L -> %rsi, x -> %rdx, y -> %rcx
# Uses AVX (256-bit), no FMA, no AVX-512.

    .text
    .globl  trmv
    .type   trmv, @function
    .align  16
trmv:
    # r8  : i (row index)
    # rax : j (column index inside row)
    # r9  : vector loop limit (i - 2)
    # r10 : &L[i*n] (current row base)
    # ymm0: vector accumulator, xmm1: scalar accumulator
    xorl    %r8d, %r8d               # i = 0
    movq    %rsi, %r10               # row pointer = L (row 0)

.Louter:
    vxorpd  %ymm0, %ymm0, %ymm0      # vector accumulator = 0
    vxorpd  %xmm1, %xmm1, %xmm1      # scalar accumulator = 0
    xorl    %eax, %eax               # j = 0
    leaq    -2(%r8), %r9             # vector loop handles j while j < i-2
                                     # (i.e. j, j+1, j+2, j+3 all <= i)

    # ---- vectorized part: 4 doubles per iteration ----
.Lvec:
    cmpq    %r9, %rax
    jge     .Ltail
    vmovupd (%r10,%rax,8), %ymm2     # L[i*n + j .. j+3]
    vmulpd  (%rdx,%rax,8), %ymm2, %ymm2   # * x[j .. j+3]
    vaddpd  %ymm2, %ymm0, %ymm0      # accumulate
    addq    $4, %rax
    jmp     .Lvec

    # ---- scalar tail: remaining elements, including j == i ----
.Ltail:
    cmpq    %r8, %rax
    jg      .Lcombine
    vmovsd  (%r10,%rax,8), %xmm2     # L[i*n + j]
    vmulsd  (%rdx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rax
    jmp     .Ltail

    # ---- horizontal add of the 4-lane accumulator, add scalar part, store ----
.Lcombine:
    vextractf128 $1, %ymm0, %xmm2    # xmm2 = [a2, a3] (high lane partials)
    vaddpd  %xmm2, %xmm0, %xmm0      # xmm0 = [a0+a2, a1+a3]
    vhaddpd %xmm0, %xmm0, %xmm0      # xmm0 = [(a0+a1)+(a2+a3), same]
    vaddsd  %xmm1, %xmm0, %xmm0      # + scalar tail
    vmovsd  %xmm0, (%rcx,%r8,8)      # y[i]

    leaq    (%r10,%rdi,8), %r10      # advance row pointer by n doubles
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Louter

    vzeroupper
    ret
.Lend:
    .size   trmv, .Lend - trmv
