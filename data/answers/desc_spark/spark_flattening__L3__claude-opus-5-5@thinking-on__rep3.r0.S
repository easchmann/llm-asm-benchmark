    .text
    .globl spark_flattening
    .type spark_flattening, @function
# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
# Cell j is at q + 56*(j+3); fields: u at +8, p at +32, gamma at +40.

.macro FVAL
    # input: %rax -> cell j ; output: %xmm0 = value for j
    movsd   88(%rax), %xmm1          # p(j+1)
    subsd   -24(%rax), %xmm1         # - p(j-1)
    andpd   %xmm14, %xmm1            # d = |...|
    movsd   144(%rax), %xmm2         # p(j+2)
    subsd   -80(%rax), %xmm2         # - p(j-2)
    andpd   %xmm14, %xmm2
    maxsd   %xmm15, %xmm2            # max(|...|, 1e-99)
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3             # beta
    movsd   40(%rax), %xmm2          # gamma(j)
    mulsd   32(%rax), %xmm2          # gamma*p(j)
    divsd   %xmm2, %xmm1             # z
    movapd  %xmm8, %xmm0
    subsd   %xmm3, %xmm0             # 0.85 - beta
    divsd   %xmm9, %xmm0             # /(0.85-0.75)
    minsd   %xmm12, %xmm0
    maxsd   %xmm13, %xmm0            # clamp [0,1]
    movapd  %xmm10, %xmm2
    subsd   %xmm1, %xmm2             # 0.75 - z
    divsd   %xmm11, %xmm2            # /(0.75-0.25)
    minsd   %xmm12, %xmm2            # cap at 1
    maxsd   %xmm2, %xmm0
    movsd   64(%rax), %xmm3          # u(j+1)
    cmpltsd -48(%rax), %xmm3         # mask = u(j+1) < u(j-1)
    andpd   %xmm3, %xmm0
    andnpd  %xmm12, %xmm3            # ~mask & 1.0
    orpd    %xmm3, %xmm0
.endm

spark_flattening:
    movsd   .Lc085(%rip), %xmm8
    movsd   .Lc075(%rip), %xmm10
    movapd  %xmm8, %xmm9
    subsd   %xmm10, %xmm9            # 0.85 - 0.75
    movsd   .Lc025(%rip), %xmm11
    movapd  %xmm10, %xmm1
    subsd   %xmm11, %xmm1            # 0.75 - 0.25
    movapd  %xmm1, %xmm11
    movsd   .Lone(%rip), %xmm12
    xorpd   %xmm13, %xmm13
    movsd   .Labsmask(%rip), %xmm14
    movsd   .Ltiny(%rip), %xmm15

    leaq    112(%rsi), %rax          # cell j = -1
    FVAL
    movapd  %xmm0, %xmm5             # f(-1)
    addq    $56, %rax
    FVAL
    movapd  %xmm0, %xmm6             # f(0)
    addq    $56, %rax                # cell j = 1

    xorl    %ecx, %ecx
.Lloop:
    FVAL                             # f(i+1)
    movapd  %xmm5, %xmm7
    minsd   %xmm6, %xmm7
    minsd   %xmm0, %xmm7
    movsd   %xmm7, (%rdx,%rcx,8)
    movapd  %xmm6, %xmm5
    movapd  %xmm0, %xmm6
    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 8
.Lc085:     .double 0.85
.Lc075:     .double 0.75
.Lc025:     .double 0.25
.Lone:      .double 1.0
.Ltiny:     .double 1e-99
.Labsmask:  .quad 0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
