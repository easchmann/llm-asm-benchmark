# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes  y[i] = sum_{j<=i} L[i*n+j] * x[j]  (lower triangular, row-major).
#
# System V AMD64: n -> rdi, L -> rsi, x -> rdx, y -> rcx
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
    xor     r8d, r8d                 # i = 0
    mov     r10, rsi                 # row pointer = L (row 0)

.Louter:
    vxorpd  ymm0, ymm0, ymm0         # vector accumulator = 0
    vxorpd  xmm1, xmm1, xmm1         # scalar accumulator = 0
    xor     eax, eax                 # j = 0
    lea     r9, [r8 - 2]             # vector loop handles j while j < i-2
                                     # (i.e. j, j+1, j+2, j+3 all <= i)

    # ---- vectorized part: 4 doubles per iteration ----
.Lvec:
    cmp     rax, r9
    jge     .Ltail
    vmovupd ymm2, [r10 + rax*8]      # L[i*n + j .. j+3]
    vmulpd  ymm2, ymm2, [rdx + rax*8]# * x[j .. j+3]
    vaddpd  ymm0, ymm0, ymm2         # accumulate
    add     rax, 4
    jmp     .Lvec

    # ---- scalar tail: remaining elements, including j == i ----
.Ltail:
    cmp     rax, r8
    jg      .Lcombine
    vmovsd  xmm2, [r10 + rax*8]      # L[i*n + j]
    vmulsd  xmm2, xmm2, [rdx + rax*8]
    vaddsd  xmm1, xmm1, xmm2
    inc     rax
    jmp     .Ltail

    # ---- horizontal add of the 4-lane accumulator, add scalar part, store ----
.Lcombine:
    vhaddpd     ymm0, ymm0, ymm0     # lanes: [a0+a1, a0+a1, a2+a3, a2+a3]
    vextractf128 xmm2, ymm0, 1        # xmm2 = a2+a3 (both lanes)
    vaddsd      xmm0, xmm0, xmm2     # (a0+a1) + (a2+a3)
    vaddsd      xmm0, xmm0, xmm1     # + scalar tail
    vmovsd      [rcx + r8*8], xmm0   # y[i]

    lea     r10, [r10 + rdi*8]       # advance row pointer by n doubles
    inc     r8
    cmp     r8, rdi
    jl      .Louter

    vzeroupper
    ret
.Lend:
    .size   trmv, .Lend - trmv
