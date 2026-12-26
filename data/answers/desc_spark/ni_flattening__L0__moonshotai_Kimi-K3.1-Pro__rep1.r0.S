    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    movq    %rdi, %rcx
    addq    $112, %rsi              # Point to Q(i, DENS) for i = 0

.Lloop:
    # dp = abs(Q(i+1,PRES) - Q(i-1,PRES))
    movsd   88(%rsi), %xmm0
    subsd   -24(%rsi), %xmm0
    andpd   .LC_abs_mask(%rip), %xmm0

    # dp2 = abs(Q(i+2,PRES) - Q(i-2,PRES))
    movsd   144(%rsi), %xmm1
    subsd   -80(%rsi), %xmm1
    andpd   .LC_abs_mask(%rip), %xmm1

    # dp2 = dp2 > 1e-99 ? dp2 : 1e-99
    maxsd   .LC_tiny(%rip), %xmm1

    # b = dp / dp2
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    # a = clamp((0.85 - b) / 0.10, 0.0, 1.0)
    movsd   .LC_0p85(%rip), %xmm3
    subsd   %xmm2, %xmm3
    divsd   .LC_0p10(%rip), %xmm3
    minsd   .LC_one(%rip), %xmm3
    maxsd   .LC_zero(%rip), %xmm3

    # Enter the z/fz calculation only if Q(i+1,VELX) < Q(i,VELX).
    # Comparing in the opposite direction lets JBE also handle unordered input.
    movsd   8(%rsi), %xmm4
    ucomisd 64(%rsi), %xmm4
    jbe     .Lstore_one

    # z = dp / (Q(i,GAMC) * Q(i,PRES))
    movsd   40(%rsi), %xmm1
    mulsd   32(%rsi), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    # fz = min((0.75 - z) / 0.50, 1.0)
    movsd   .LC_0p75(%rip), %xmm4
    subsd   %xmm2, %xmm4
    divsd   .LC_0p50(%rip), %xmm4
    minsd   .LC_one(%rip), %xmm4

    # f = a > fz ? a : fz, followed by f = min(f, 1.0)
    maxsd   %xmm4, %xmm3
    minsd   .LC_one(%rip), %xmm3
    movsd   %xmm3, (%rdx)
    jmp     .Lnext

.Lstore_one:
    movsd   .LC_one(%rip), %xmm0
    movsd   %xmm0, (%rdx)

.Lnext:
    addq    $56, %rsi               # Advance by one seven-double cell
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lloop
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 4
.LC_abs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LC_tiny:
    .double 1.0e-99
.LC_0p85:
    .double 0.85
.LC_0p10:
    .double 0.10
.LC_0p75:
    .double 0.75
.LC_0p50:
    .double 0.50
.LC_one:
    .double 1.0
.LC_zero:
    .double 0.0

    .section .note.GNU-stack,"",@progbits
