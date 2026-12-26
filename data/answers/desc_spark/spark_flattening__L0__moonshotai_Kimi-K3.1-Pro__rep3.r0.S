    .text
    .p2align 4
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    #
    # r8 initially addresses cell ii = -1, the first ii for i = 0.
    # A cell base is q + 56 * (cell + 3).
    leaq    112(%rsi), %r8

    # xmm8-xmm15 hold loop-invariant constants.
    movapd  .Labs_mask(%rip), %xmm8
    xorpd   %xmm9, %xmm9                 # 0.0
    movsd   .Lhalf(%rip), %xmm10         # 0.5
    movsd   .Lc075(%rip), %xmm11         # 0.75
    movsd   .Lf_denominator(%rip), %xmm12 # 0.85 - 0.75
    movsd   .Lc085(%rip), %xmm13         # 0.85
    movsd   .Ltiny(%rip), %xmm14         # 1e-99
    movsd   .Lone(%rip), %xmm15          # 1.0

.Louter_loop:
    movapd  %xmm15, %xmm0                # m = 1.0
    movq    %r8, %r9                     # base of current cell ii
    movl    $3, %eax

.Linner_loop:
    # Offsets relative to the base of cell ii:
    #   Q(ii+1,PRES) = +88       Q(ii-1,PRES) = -24
    #   Q(ii+2,PRES) = +144      Q(ii-2,PRES) = -80
    #   Q(ii,PRES)   = +32       Q(ii,GAMC)   = +40
    #   Q(ii+1,VELX) = +64       Q(ii-1,VELX) = -48
    movsd   88(%r9), %xmm1
    subsd   -24(%r9), %xmm1              # dp
    movsd   144(%r9), %xmm2
    subsd   -80(%r9), %xmm2              # dp2

    andpd   %xmm8, %xmm1                 # ad = |dp|
    andpd   %xmm8, %xmm2                 # ad2 = |dp2|

    # beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99)
    movapd  %xmm2, %xmm3
    ucomisd %xmm14, %xmm2
    ja      .Ldenominator_ready
    movapd  %xmm14, %xmm3
.Ldenominator_ready:
    movapd  %xmm1, %xmm4
    divsd   %xmm3, %xmm4                 # xmm4 = beta

    # z = ad / (gamma * pressure)
    movsd   40(%r9), %xmm3
    mulsd   32(%r9), %xmm3
    movapd  %xmm1, %xmm5
    divsd   %xmm3, %xmm5                 # xmm5 = z

    # f = (0.85 - beta) / (0.85 - 0.75)
    movapd  %xmm13, %xmm3
    subsd   %xmm4, %xmm3
    divsd   %xmm12, %xmm3

    # f = f < 1.0 ? f : 1.0
    # Comparing 1.0 with f makes JA true exactly when f < 1.0.
    ucomisd %xmm3, %xmm15
    ja      .Lf_upper_clamped
    movapd  %xmm15, %xmm3
.Lf_upper_clamped:

    # f = f > 0.0 ? f : 0.0
    ucomisd %xmm9, %xmm3
    ja      .Lf_clamped
    movapd  %xmm9, %xmm3
.Lf_clamped:

    # Test Q(ii+1,VELX) < Q(ii-1,VELX), expressed as previous > next.
    movsd   -48(%r9), %xmm4
    ucomisd 64(%r9), %xmm4
    ja      .Lvelocity_decreasing

    movapd  %xmm15, %xmm3                # f = 1.0
    jmp     .Lhave_f

.Lvelocity_decreasing:
    # fz = (0.75 - z) / 0.5
    movapd  %xmm11, %xmm4
    subsd   %xmm5, %xmm4
    divsd   %xmm10, %xmm4

    # fz = fz < 1.0 ? fz : 1.0
    ucomisd %xmm4, %xmm15
    ja      .Lfz_upper_clamped
    movapd  %xmm15, %xmm4
.Lfz_upper_clamped:

    # f = f > fz ? f : fz
    ucomisd %xmm4, %xmm3
    ja      .Lhave_f
    movapd  %xmm4, %xmm3

.Lhave_f:
    # m = m < f ? m : f
    # Compare f with m: JA means f > m, i.e. m < f, so retain m.
    ucomisd %xmm0, %xmm3
    ja      .Lkeep_m
    movapd  %xmm3, %xmm0
.Lkeep_m:

    addq    $56, %r9                     # advance to the next ii
    decl    %eax
    jne     .Linner_loop

    movsd   %xmm0, (%rdx)
    addq    $8, %rdx
    addq    $56, %r8                     # first ii for the next i
    decq    %rdi
    jne     .Louter_loop

    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 4
.Labs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Lhalf:
    .double 0.5
.Lc075:
    .double 0.75
.Lf_denominator:
    # The rounded double value of the constant expression 0.85 - 0.75.
    .double 0.09999999999999998
.Lc085:
    .double 0.85
.Ltiny:
    .double 1.0e-99
.Lone:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
