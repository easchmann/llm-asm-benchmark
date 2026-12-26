# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
# Cell j base pointer r = q + 56*(j+3):
#   u[j]=8(r) p[j]=32(r) gamma[j]=40(r)
#   p[j+1]=88(r) p[j-1]=-24(r) p[j+2]=144(r) p[j-2]=-80(r)
#   u[j+1]=64(r) u[j-1]=-48(r)

        .section .rodata
        .align 16
.Labsmask:
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lone:
        .double 1.0
.Lzero:
        .double 0.0
.Ltiny:
        .double 1e-99
.Lc085:
        .double 0.85
.Lc075:
        .double 0.75
.Lc025:
        .double 0.25

        .text
        .globl spark_flattening
        .type spark_flattening, @function
spark_flattening:
        movapd  .Labsmask(%rip), %xmm10
        movsd   .Lone(%rip), %xmm11          # 1.0
        movsd   .Lzero(%rip), %xmm12         # 0.0
        movsd   .Ltiny(%rip), %xmm13         # 1e-99
        movsd   .Lc085(%rip), %xmm14         # 0.85
        movsd   .Lc075(%rip), %xmm15         # 0.75
        movapd  %xmm14, %xmm8
        subsd   %xmm15, %xmm8                # 0.85 - 0.75
        movapd  %xmm15, %xmm9
        subsd   .Lc025(%rip), %xmm9          # 0.75 - 0.25

        xorl    %ecx, %ecx                   # i = 0
        leaq    112(%rsi), %r8               # pointer to cell j = i-1 (index i+2)
.Louter:
        movapd  %xmm11, %xmm7                # m = 1
        movq    %r8, %r9
        movl    $3, %eax
.Linner:
        movsd   64(%r9), %xmm0               # u[j+1]
        ucomisd -48(%r9), %xmm0              # compare with u[j-1]
        jae     .Lskip                       # not (u[j+1] < u[j-1]) -> f = 1, m unchanged

        # d1 = |p[j+1] - p[j-1]|
        movsd   88(%r9), %xmm0
        subsd   -24(%r9), %xmm0
        andpd   %xmm10, %xmm0
        # d2 = |p[j+2] - p[j-2]|
        movsd   144(%r9), %xmm1
        subsd   -80(%r9), %xmm1
        andpd   %xmm10, %xmm1
        maxsd   %xmm13, %xmm1                # max(d2, 1e-99)
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2                 # beta
        movapd  %xmm14, %xmm3
        subsd   %xmm2, %xmm3                 # 0.85 - beta
        divsd   %xmm8, %xmm3
        minsd   %xmm11, %xmm3                # min(1, .)
        maxsd   %xmm12, %xmm3                # max(0, .)  -> f

        # z = d1 / (gamma[j] * p[j])
        movsd   40(%r9), %xmm4
        mulsd   32(%r9), %xmm4
        movapd  %xmm0, %xmm5
        divsd   %xmm4, %xmm5                 # z
        movapd  %xmm15, %xmm6
        subsd   %xmm5, %xmm6                 # 0.75 - z
        divsd   %xmm9, %xmm6
        minsd   %xmm11, %xmm6                # min(1, .)
        maxsd   %xmm6, %xmm3                 # f = max(f, .)
        minsd   %xmm3, %xmm7                 # m = min(m, f)
.Lskip:
        addq    $56, %r9
        decl    %eax
        jnz     .Linner

        movsd   %xmm7, (%rdx,%rcx,8)
        addq    $56, %r8
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Louter
        ret
        .size spark_flattening, .-spark_flattening

        .section .note.GNU-stack,"",@progbits
