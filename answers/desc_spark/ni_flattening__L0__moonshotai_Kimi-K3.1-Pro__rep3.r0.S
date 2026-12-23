    .text
    .globl ni_flattening
    .type ni_flattening, @function
    .p2align 4
ni_flattening:
    # Point rsi at Q(0, DENS); each cell occupies 56 bytes.
    addq $112, %rsi

.Lni_loop:
    # dp = abs(Q(i+1,PRES) - Q(i-1,PRES))
    movsd 88(%rsi), %xmm0
    subsd -24(%rsi), %xmm0

    # dp2 = abs(Q(i+2,PRES) - Q(i-2,PRES))
    movsd 144(%rsi), %xmm1
    subsd -80(%rsi), %xmm1

    andpd .Labs_mask(%rip), %xmm0
    andpd .Labs_mask(%rip), %xmm1

    # Denominator: dp2 > 1e-99 ? dp2 : 1e-99.
    movsd .Ltiny(%rip), %xmm2
    comisd %xmm2, %xmm1
    ja .Lni_den_ready
    movsd %xmm2, %xmm1
.Lni_den_ready:

    # xmm3 = b, xmm4 = z; preserve dp in xmm0.
    movapd %xmm0, %xmm3
    divsd %xmm1, %xmm3

    movsd 32(%rsi), %xmm1
    mulsd 40(%rsi), %xmm1
    movapd %xmm0, %xmm4
    divsd %xmm1, %xmm4

    # a = (0.85 - b) / 0.10, followed by the two ordered clamps.
    movsd .Lc085(%rip), %xmm5
    subsd %xmm3, %xmm5
    divsd .Lc010(%rip), %xmm5
    minsd .Lone(%rip), %xmm5
    maxsd .Lzero(%rip), %xmm5

    # Default f = 1.  Enter the fz calculation exactly when
    # Q(i+1,VELX) < Q(i,VELX).
    movsd .Lone(%rip), %xmm7
    movsd 8(%rsi), %xmm6
    comisd 64(%rsi), %xmm6
    jbe .Lni_cap

    # fz = (0.75 - z) / 0.50; fz = min(fz, 1).
    movsd .Lc075(%rip), %xmm7
    subsd %xmm4, %xmm7
    divsd .Lc050(%rip), %xmm7
    minsd .Lone(%rip), %xmm7

    # f = a > fz ? a : fz.  Operand order also preserves the
    # specified behavior for equality and unordered comparisons.
    maxsd %xmm7, %xmm5
    movsd %xmm5, %xmm7

.Lni_cap:
    # flat[i] = f < 1.0 ? f : 1.0
    minsd .Lone(%rip), %xmm7
    movsd %xmm7, (%rdx)

    addq $56, %rsi
    addq $8, %rdx
    decq %rdi
    jne .Lni_loop
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 4
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .p2align 3
.Ltiny:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc010:
    .double 0.10
.Lc075:
    .double 0.75
.Lc050:
    .double 0.50
.Lzero:
    .double 0.0
.Lone:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
