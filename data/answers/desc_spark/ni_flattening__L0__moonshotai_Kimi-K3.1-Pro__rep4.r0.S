    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    movq    %rdi, %rcx

    # Low-lane mask for clearing a double's sign bit.
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm15

    movsd   .LC_tiny(%rip), %xmm14       # 1e-99
    movsd   .LC_one(%rip), %xmm13        # 1.0
    xorpd   %xmm12, %xmm12               # 0.0
    movsd   .LC_085(%rip), %xmm11        # 0.85
    movsd   .LC_010(%rip), %xmm10        # 0.10
    movsd   .LC_075(%rip), %xmm9         # 0.75
    movsd   .LC_050(%rip), %xmm8         # 0.50

    # At each iteration, rsi addresses cell i-2. Consecutive cells
    # are 7 doubles (56 bytes) apart.
    .p2align 4
.Lloop:
    # dp = abs(Q(i+1,PRES) - Q(i-1,PRES))
    movsd   200(%rsi), %xmm0
    subsd   88(%rsi), %xmm0
    andpd   %xmm15, %xmm0

    # xmm1 = max-for-ternary(dp2, 1e-99), where
    # dp2 = abs(Q(i+2,PRES) - Q(i-2,PRES)).
    # With dp2 as destination and 1e-99 as source, MAXSD also
    # implements the C ternary's unordered/NaN selection.
    movsd   256(%rsi), %xmm1
    subsd   32(%rsi), %xmm1
    andpd   %xmm15, %xmm1
    maxsd   %xmm14, %xmm1

    # b = dp / denominator
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    # z = dp / (Q(i,GAMC) * Q(i,PRES))
    movsd   152(%rsi), %xmm3
    mulsd   144(%rsi), %xmm3
    movsd   %xmm0, %xmm4
    divsd   %xmm3, %xmm4

    # a = (0.85 - b) / 0.10, clamped to [0,1].
    movsd   %xmm11, %xmm5
    subsd   %xmm2, %xmm5
    divsd   %xmm10, %xmm5
    minsd   %xmm13, %xmm5
    maxsd   %xmm12, %xmm5

    # Default result when the velocity condition is false.
    movsd   %xmm13, (%rdx)

    # Test Q(i+1,VELX) < Q(i,VELX).  Comparing in the opposite
    # operand order lets JBE reject less-than-in-reverse, equality,
    # and unordered comparisons.
    movsd   120(%rsi), %xmm6
    comisd  176(%rsi), %xmm6
    jbe     .Lnext

    # fz = (0.75 - z) / 0.50, with only its upper clamp.
    movsd   %xmm9, %xmm6
    subsd   %xmm4, %xmm6
    divsd   %xmm8, %xmm6
    minsd   %xmm13, %xmm6

    # f = a > fz ? a : fz
    maxsd   %xmm6, %xmm5

    # flat[i] = f < 1.0 ? f : 1.0
    minsd   %xmm13, %xmm5
    movsd   %xmm5, (%rdx)

.Lnext:
    addq    $56, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Lloop

    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 3
.LC_tiny:
    .double 1.0e-99
.LC_one:
    .double 1.0
.LC_085:
    .double 0.85
.LC_010:
    .double 0.10
.LC_075:
    .double 0.75
.LC_050:
    .double 0.50

    .section .note.GNU-stack,"",@progbits
