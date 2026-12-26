    .text
    .p2align 4
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    # Advance rsi to the density of cell 0.  Thus, for the current cell i:
    #   P(i-2) = -80(rsi), P(i-1) = -24(rsi), P(i) = 32(rsi)
    #   P(i+1) = 88(rsi),  P(i+2) = 144(rsi)
    addq $112, %rsi

.Lloop:
    # dp = abs(P(i+1) - P(i-1))
    movsd 88(%rsi), %xmm0
    subsd -24(%rsi), %xmm0
    andpd .Labs_mask(%rip), %xmm0

    # xmm1 = max(abs(P(i+2) - P(i-2)), 1e-99)
    movsd 144(%rsi), %xmm1
    subsd -80(%rsi), %xmm1
    andpd .Labs_mask(%rip), %xmm1
    maxsd .Ltiny(%rip), %xmm1

    # b = dp / denominator
    movsd %xmm0, %xmm2
    divsd %xmm1, %xmm2

    # z = dp / (gamma * pressure)
    movsd 40(%rsi), %xmm3
    mulsd 32(%rsi), %xmm3
    movsd %xmm0, %xmm4
    divsd %xmm3, %xmm4

    # a = clamp((0.85 - b) / 0.10, 0, 1)
    movsd .Lc085(%rip), %xmm5
    subsd %xmm2, %xmm5
    divsd .Lc010(%rip), %xmm5
    minsd .Lone(%rip), %xmm5
    maxsd .Lzero(%rip), %xmm5

    # Default f = 1.  Test VELX(i+1) < VELX(i), ordered.
    movsd .Lone(%rip), %xmm7
    movsd 8(%rsi), %xmm6
    comisd 64(%rsi), %xmm6
    jbe .Lstore

    # fz = min((0.75 - z) / 0.50, 1)
    movsd .Lc075(%rip), %xmm6
    subsd %xmm4, %xmm6
    divsd .Lc050(%rip), %xmm6
    minsd .Lone(%rip), %xmm6

    # f = max(a, fz)
    maxsd %xmm6, %xmm5
    movsd %xmm5, %xmm7

.Lstore:
    # flat[i] = min(f, 1)
    minsd .Lone(%rip), %xmm7
    movsd %xmm7, (%rdx)

    addq $56, %rsi
    addq $8, %rdx
    decq %rdi
    jne .Lloop
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 4
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Ltiny:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc010:
    .double 0.10
.Lzero:
    .double 0.0
.Lone:
    .double 1.0
.Lc075:
    .double 0.75
.Lc050:
    .double 0.50

    .section .note.GNU-stack,"",@progbits
