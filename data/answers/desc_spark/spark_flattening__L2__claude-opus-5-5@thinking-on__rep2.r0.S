    .text
    .globl  spark_flattening
    .type   spark_flattening, @function

# void spark_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat
#
# The loop walks j = -1 .. n and keeps a rolling window of f values:
#   xmm6 = f_{j-2}, xmm7 = f_{j-1}
# Once f_j is known, flat[j-1] = min(f_{j-2}, f_{j-1}, f_j).
#
# Constant registers:
#   xmm8  = 0.85
#   xmm9  = 0.85 - 0.75 (computed at run time)
#   xmm10 = 0.75
#   xmm11 = 0.75 - 0.25 (computed at run time)
#   xmm12 = 1.0
#   xmm13 = 0.0
#   xmm14 = abs mask
#   xmm15 = eta = 1e-99
#
# rax points at cell j, at q + 56*(j+3). Offsets used:
#   p_{j+1} = 88,  p_{j-1} = -24
#   p_{j+2} = 144, p_{j-2} = -80
#   p_j = 32, gamma_j = 40
#   u_{j+1} = 64,  u_{j-1} = -48

# Computes f_j for the cell at rax and leaves it in xmm3.
.macro COMPUTE_F
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    andpd   %xmm14, %xmm0           # dp = |p_{j+1} - p_{j-1}|
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   %xmm14, %xmm1           # |p_{j+2} - p_{j-2}|
    maxsd   %xmm15, %xmm1           # max(that, eta)
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2            # b
    movsd   40(%rax), %xmm3
    mulsd   32(%rax), %xmm3         # gamma * p
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4            # Z
    movapd  %xmm8, %xmm1
    subsd   %xmm2, %xmm1
    divsd   %xmm9, %xmm1
    minsd   %xmm12, %xmm1
    maxsd   %xmm13, %xmm1           # a
    movapd  %xmm10, %xmm2
    subsd   %xmm4, %xmm2
    divsd   %xmm11, %xmm2
    minsd   %xmm12, %xmm2
    maxsd   %xmm1, %xmm2            # max(a, min(1, t))
    movsd   64(%rax), %xmm3
    cmpltsd -48(%rax), %xmm3        # mask = u_{j+1} < u_{j-1}
    andpd   %xmm3, %xmm2
    andnpd  %xmm12, %xmm3           # ~mask & 1.0
    orpd    %xmm2, %xmm3            # f_j
.endm

spark_flattening:
    # constants
    movsd   .Lc085(%rip), %xmm8
    movsd   .Lc075(%rip), %xmm10
    movapd  %xmm8, %xmm9
    subsd   %xmm10, %xmm9           # 0.85 - 0.75
    movapd  %xmm10, %xmm11
    subsd   .Lc025(%rip), %xmm11    # 0.75 - 0.25
    movsd   .Lone(%rip), %xmm12
    xorpd   %xmm13, %xmm13
    movapd  .Labsmask(%rip), %xmm14
    movsd   .Leta(%rip), %xmm15

    leaq    112(%rsi), %rax         # cell j = -1: q + 56*2

    COMPUTE_F                       # f_{-1}
    movapd  %xmm3, %xmm6
    addq    $56, %rax
    COMPUTE_F                       # f_0
    movapd  %xmm3, %xmm7
    addq    $56, %rax

    xorl    %ecx, %ecx              # output index i
.Lloop:
    COMPUTE_F                       # f_{i+1}
    movapd  %xmm6, %xmm0
    minsd   %xmm7, %xmm0
    minsd   %xmm3, %xmm0
    movsd   %xmm0, (%rdx,%rcx,8)
    movapd  %xmm7, %xmm6
    movapd  %xmm3, %xmm7
    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

    ret
    .size   spark_flattening, .-spark_flattening

    .section .rodata
    .align  16
.Labsmask:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lc025:
    .double 0.25
.Lone:
    .double 1.0
.Leta:
    .double 1e-99

    .section .note.GNU-stack,"",@progbits
