# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat

        .text

# Computes the per-cell value for the cell at %r8 into %xmm0
# Requires: xmm12 = abs mask, xmm13 = 1.0, xmm14 = 0.85-0.75,
#           xmm15 = 0.85, xmm9 = 0.0
.macro FLATVAL
        movsd   88(%r8), %xmm1          # P(j+1)
        subsd   -24(%r8), %xmm1         # - P(j-1)
        andpd   %xmm12, %xmm1           # d
        movsd   144(%r8), %xmm2         # P(j+2)
        subsd   -80(%r8), %xmm2         # - P(j-2)
        andpd   %xmm12, %xmm2
        maxsd   .Ltiny(%rip), %xmm2     # max(|..|, 1e-99)
        movapd  %xmm1, %xmm3
        divsd   %xmm2, %xmm3            # beta
        movsd   40(%r8), %xmm4          # gamma(j)
        mulsd   32(%r8), %xmm4          # * P(j)
        movapd  %xmm1, %xmm5
        divsd   %xmm4, %xmm5            # z
        movapd  %xmm15, %xmm6
        subsd   %xmm3, %xmm6            # 0.85 - beta
        divsd   %xmm14, %xmm6           # / (0.85-0.75)
        maxsd   %xmm9, %xmm6            # clamp >= 0
        minsd   %xmm13, %xmm6           # clamp <= 1
        movsd   .L075(%rip), %xmm7
        subsd   %xmm5, %xmm7            # 0.75 - z
        divsd   .Lhalf(%rip), %xmm7     # / (0.75-0.25)
        minsd   %xmm13, %xmm7           # cap at 1
        maxsd   %xmm7, %xmm6            # larger of the two
        movapd  %xmm13, %xmm0           # default 1.0
        movsd   -48(%r8), %xmm8         # U(j-1)
        ucomisd 64(%r8), %xmm8          # compare U(j-1) with U(j+1)
        jbe     1f                      # not (U(j-1) > U(j+1)) -> 1.0
        movapd  %xmm6, %xmm0
1:
.endm

        .globl  spark_flattening
        .type   spark_flattening, @function
spark_flattening:
        movabsq $0x7fffffffffffffff, %rax
        movq    %rax, %xmm12            # abs mask
        movsd   .Lone(%rip), %xmm13     # 1.0
        movsd   .L085(%rip), %xmm15     # 0.85
        movapd  %xmm15, %xmm14
        subsd   .L075(%rip), %xmm14     # 0.85 - 0.75 (exact)
        xorpd   %xmm9, %xmm9            # 0.0

        leaq    112(%rsi), %r8          # cell j = -1 (index 2 * 56 bytes)

        FLATVAL                         # value for j = -1
        movapd  %xmm0, %xmm10
        addq    $56, %r8

        FLATVAL                         # value for j = 0
        movapd  %xmm0, %xmm11
        addq    $56, %r8

        xorq    %rcx, %rcx
.Lloop:
        FLATVAL                         # value for j = i+1
        movapd  %xmm10, %xmm2
        minsd   %xmm11, %xmm2
        minsd   %xmm0, %xmm2
        movsd   %xmm2, (%rdx,%rcx,8)
        movapd  %xmm11, %xmm10
        movapd  %xmm0, %xmm11
        addq    $56, %r8
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop
        ret
        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .align  8
.Ltiny: .double 1e-99
.Lone:  .double 1.0
.L085:  .double 0.85
.L075:  .double 0.75
.Lhalf: .double 0.5

        .section .note.GNU-stack,"",@progbits
