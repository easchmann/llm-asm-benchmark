# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
#
# Cell k (k = -3 .. n+2) starts at byte offset 56*(k+3) in q.
# Field offsets: u = +8, p = +32, gamma = +40.
# %rsi points to the start of cell j, so:
#   cell j-2 = -112, j-1 = -56, j+1 = +56, j+2 = +112

        .section .rodata
        .align 16
.Labsmask:
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lc085:   .double 0.85
.Lc075:   .double 0.75
.Lc025:   .double 0.25
.Lone:    .double 1.0
.Lzero:   .double 0.0
.Ltiny:   .double 1e-99

        .text

# Computes the value for the cell at %rsi and leaves it in %xmm5.
# Clobbers xmm0-xmm7.
.macro COMPUTE_V
        movsd   88(%rsi), %xmm0          # p(j+1)
        subsd   -24(%rsi), %xmm0         # - p(j-1)
        andpd   %xmm15, %xmm0            # d
        movsd   144(%rsi), %xmm1         # p(j+2)
        subsd   -80(%rsi), %xmm1         # - p(j-2)
        andpd   %xmm15, %xmm1
        maxsd   .Ltiny(%rip), %xmm1      # max(|..|, 1e-99)
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2             # beta
        movsd   40(%rsi), %xmm3          # gamma(j)
        mulsd   32(%rsi), %xmm3          # gamma * p(j)
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4             # z
        movapd  %xmm8, %xmm5             # 0.85
        subsd   %xmm2, %xmm5             # 0.85 - beta
        divsd   %xmm9, %xmm5             # / (0.85-0.75)
        minsd   %xmm12, %xmm5            # min(.,1)
        maxsd   .Lzero(%rip), %xmm5      # max(.,0)
        movapd  %xmm10, %xmm6            # 0.75
        subsd   %xmm4, %xmm6             # 0.75 - z
        divsd   %xmm11, %xmm6            # / (0.75-0.25)
        minsd   %xmm12, %xmm6            # min(.,1)
        maxsd   %xmm6, %xmm5             # max(a,b)
        movsd   64(%rsi), %xmm7          # u(j+1)
        ucomisd -48(%rsi), %xmm7         # compare u(j+1) with u(j-1)
        jb      1f                       # u(j+1) < u(j-1): keep value
        movapd  %xmm12, %xmm5            # else 1.0
1:
.endm

        .globl  spark_flattening
        .type   spark_flattening, @function
spark_flattening:
        movapd  .Labsmask(%rip), %xmm15
        movsd   .Lc085(%rip), %xmm8
        movsd   .Lc075(%rip), %xmm10
        movapd  %xmm8, %xmm9
        subsd   %xmm10, %xmm9            # 0.85 - 0.75 (exact)
        movapd  %xmm10, %xmm11
        subsd   .Lc025(%rip), %xmm11     # 0.75 - 0.25 = 0.5
        movsd   .Lone(%rip), %xmm12

        addq    $112, %rsi               # cell j = -1
        COMPUTE_V
        movapd  %xmm5, %xmm13            # v(-1)
        addq    $56, %rsi                # cell j = 0
        COMPUTE_V
        movapd  %xmm5, %xmm14            # v(0)

        xorl    %ecx, %ecx
.Lloop:
        addq    $56, %rsi                # cell j = i+1
        COMPUTE_V
        movapd  %xmm13, %xmm0
        minsd   %xmm14, %xmm0
        minsd   %xmm5, %xmm0
        movsd   %xmm0, (%rdx,%rcx,8)
        movapd  %xmm14, %xmm13
        movapd  %xmm5, %xmm14
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop
        ret
        .size   spark_flattening, .-spark_flattening

        .section .note.GNU-stack,"",@progbits
