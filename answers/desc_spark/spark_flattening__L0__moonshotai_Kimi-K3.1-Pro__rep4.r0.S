    .section .rodata
    .p2align 4
.Labs_mask:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Lone:
    .double 1.0
.Lepsilon:
    .double 1e-99
.Lconst_085:
    .double 0.85
.Lconst_075:
    .double 0.75
.Lconst_05:
    .double 0.5

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function
spark_flattening:
    # xmm9 = 1.0, xmm10 = 0.0
    movsd   .Lone(%rip), %xmm9
    xorpd   %xmm10, %xmm10

    # xmm13 = 0.85 - 0.75
    movsd   .Lconst_085(%rip), %xmm13
    subsd   .Lconst_075(%rip), %xmm13

    # For i = 0, the first inner cell is ii = -1.  Its stored cell
    # begins at q + 7 * (-1 + 3), hence at byte offset 112.
    leaq    112(%rsi), %r8
    movq    %rdi, %r10

.Louter_loop:
    movapd  %xmm9, %xmm15           # m = 1.0
    movq    %r8, %r9                # base of stored cell ii + 3
    movl    $3, %ecx

.Linner_loop:
    # dp = Q(ii + 1, PRES) - Q(ii - 1, PRES)
    movsd   88(%r9), %xmm0
    subsd   -24(%r9), %xmm0

    # dp2 = Q(ii + 2, PRES) - Q(ii - 2, PRES)
    movsd   144(%r9), %xmm1
    subsd   -80(%r9), %xmm1

    # xmm2 = ad, xmm3 = ad2
    movapd  %xmm0, %xmm2
    andpd   .Labs_mask(%rip), %xmm2
    movapd  %xmm1, %xmm3
    andpd   .Labs_mask(%rip), %xmm3

    # xmm4 = ad2 > 1e-99 ? ad2 : 1e-99
    movapd  %xmm3, %xmm4
    ucomisd .Lepsilon(%rip), %xmm3
    ja      .Ldenominator_ready
    movsd   .Lepsilon(%rip), %xmm4
.Ldenominator_ready:

    # xmm5 = beta = ad / denominator
    movapd  %xmm2, %xmm5
    divsd   %xmm4, %xmm5

    # xmm7 = z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    movsd   40(%r9), %xmm6
    mulsd   32(%r9), %xmm6
    movapd  %xmm2, %xmm7
    divsd   %xmm6, %xmm7

    # xmm8 = f = (0.85 - beta) / (0.85 - 0.75)
    movsd   .Lconst_085(%rip), %xmm8
    subsd   %xmm5, %xmm8
    divsd   %xmm13, %xmm8

    # f = f < 1.0 ? f : 1.0
    # Comparing 1.0 with f and using ja also handles NaN like the C code.
    ucomisd %xmm8, %xmm9
    ja      .Lf_high_clamped
    movapd  %xmm9, %xmm8
.Lf_high_clamped:

    # f = f > 0.0 ? f : 0.0
    ucomisd %xmm10, %xmm8
    ja      .Lf_low_clamped
    movapd  %xmm10, %xmm8
.Lf_low_clamped:

    # Test Q(ii + 1, VELX) < Q(ii - 1, VELX).
    movsd   64(%r9), %xmm11
    movsd   -48(%r9), %xmm12
    ucomisd %xmm11, %xmm12
    ja      .Lcompression

    # Non-compressive case: f = 1.0.
    movapd  %xmm9, %xmm8
    jmp     .Lhave_f

.Lcompression:
    # fz = (0.75 - z) / 0.5
    movsd   .Lconst_075(%rip), %xmm11
    subsd   %xmm7, %xmm11
    divsd   .Lconst_05(%rip), %xmm11

    # fz = fz < 1.0 ? fz : 1.0
    ucomisd %xmm11, %xmm9
    ja      .Lfz_high_clamped
    movapd  %xmm9, %xmm11
.Lfz_high_clamped:

    # f = f > fz ? f : fz
    ucomisd %xmm11, %xmm8
    ja      .Lhave_f
    movapd  %xmm11, %xmm8

.Lhave_f:
    # m = m < f ? m : f
    ucomisd %xmm15, %xmm8
    ja      .Lkeep_m
    movapd  %xmm8, %xmm15
.Lkeep_m:

    addq    $56, %r9                # advance to the next cell ii
    decl    %ecx
    jne     .Linner_loop

    movsd   %xmm15, (%rdx)
    addq    $8, %rdx
    addq    $56, %r8                # advance outer cell base
    decq    %r10
    jne     .Louter_loop

    ret
    .size   spark_flattening, .-spark_flattening

    .section .note.GNU-stack,"",@progbits
