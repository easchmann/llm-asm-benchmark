# void spark_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat
#
# Cell ii starts at q + 56*(ii+3) bytes.
# Field offsets within a cell: VELX = 8, PRES = 32, GAMC = 40.
#
# The flattening coefficient f(ii) is computed once per cell and kept in
# a 3-wide rolling window (xmm8, xmm9, xmm10).
# flat[i] = min over f(i-1), f(i), f(i+1), applied with the same
# ternary ordering as the C code.
#
# Constant registers:
#   xmm6  = 0.75
#   xmm7  = 0.0
#   xmm11 = 1.0
#   xmm12 = 0.85 - 0.75 (computed at runtime, matching C double arithmetic)
#   xmm13 = 0.85
#   xmm14 = 1e-99
#   xmm15 = abs mask

        .text
        .globl  spark_flattening
        .type   spark_flattening, @function

# FCALC dst: rax points to cell ii. Writes f(ii) to \dst.
# Clobbers xmm0-xmm5.
.macro FCALC dst
        movsd   88(%rax), %xmm0         # P(ii+1)
        subsd   -24(%rax), %xmm0        # - P(ii-1)
        andpd   %xmm15, %xmm0           # ad
        movsd   144(%rax), %xmm1        # P(ii+2)
        subsd   -80(%rax), %xmm1        # - P(ii-2)
        andpd   %xmm15, %xmm1           # ad2
        maxsd   %xmm14, %xmm1           # ad2 > 1e-99 ? ad2 : 1e-99
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2            # beta
        movsd   40(%rax), %xmm3         # gamma(ii)
        mulsd   32(%rax), %xmm3         # * P(ii)
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4            # z
        movapd  %xmm13, %xmm5
        subsd   %xmm2, %xmm5            # 0.85 - beta
        divsd   %xmm12, %xmm5           # / (0.85 - 0.75)
        minsd   %xmm11, %xmm5           # f < 1 ? f : 1
        maxsd   %xmm7, %xmm5            # f > 0 ? f : 0
        movsd   -48(%rax), %xmm1        # u(ii-1)
        ucomisd 64(%rax), %xmm1         # u(ii-1) > u(ii+1) ?
        ja      1f
        movapd  %xmm11, \dst            # f = 1.0
        jmp     2f
1:
        movapd  %xmm6, %xmm3
        subsd   %xmm4, %xmm3            # 0.75 - z
        divsd   .Lc05(%rip), %xmm3      # / (0.75 - 0.25)
        minsd   %xmm11, %xmm3           # fz < 1 ? fz : 1
        maxsd   %xmm3, %xmm5            # f > fz ? f : fz
        movapd  %xmm5, \dst
2:
.endm

spark_flattening:
        movsd   .Lc075(%rip), %xmm6
        xorpd   %xmm7, %xmm7
        movsd   .Lc1(%rip), %xmm11
        movsd   .Lc085(%rip), %xmm13
        movapd  %xmm13, %xmm12
        subsd   %xmm6, %xmm12           # 0.85 - 0.75
        movsd   .Ltiny(%rip), %xmm14
        movq    .Labs(%rip), %xmm15

        leaq    112(%rsi), %rax         # cell -1
        FCALC   %xmm8                   # f(-1)
        addq    $56, %rax               # cell 0
        FCALC   %xmm9                   # f(0)

        xorl    %ecx, %ecx
.Lloop:
        addq    $56, %rax               # cell i+1
        FCALC   %xmm10                  # f(i+1)
        movapd  %xmm11, %xmm0           # m = 1.0
        minsd   %xmm8, %xmm0            # m = m < f ? m : f
        minsd   %xmm9, %xmm0
        minsd   %xmm10, %xmm0
        movsd   %xmm0, (%rdx,%rcx,8)
        movapd  %xmm9, %xmm8
        movapd  %xmm10, %xmm9
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop
        ret

        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .align  8
.Lc075: .double 0.75
.Lc085: .double 0.85
.Lc05:  .double 0.5
.Lc1:   .double 1.0
.Ltiny: .double 1e-99
.Labs:  .quad   0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
