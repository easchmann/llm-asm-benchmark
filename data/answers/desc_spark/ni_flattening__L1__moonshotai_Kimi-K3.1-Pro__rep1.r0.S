    .section .rodata
    .p2align 3
.LC_one:
    .double 1.0
.LC_tiny:
    .double 1.0e-99
.LC_085:
    .double 0.85
.LC_010:
    .double 0.10
.LC_075:
    .double 0.75
.LC_050:
    .double 0.50

    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    # Point rsi at cell 0.  Cells are 7 doubles = 56 bytes apart.
    addq $112, %rsi

    movsd .LC_one(%rip), %xmm14

    # Low-double absolute-value mask.
    movabsq $0x7fffffffffffffff, %rax
    movq %rax, %xmm15

.Lloop:
    # d1 = |p[i+1] - p[i-1]|
    movsd 88(%rsi), %xmm0
    subsd -24(%rsi), %xmm0
    andpd %xmm15, %xmm0

    # d2 = |p[i+2] - p[i-2]|
    movsd 144(%rsi), %xmm1
    subsd -80(%rsi), %xmm1
    andpd %xmm15, %xmm1

    # b = d1 / max(d2, 1e-99)
    maxsd .LC_tiny(%rip), %xmm1
    movapd %xmm0, %xmm2
    divsd %xmm1, %xmm2

    # z = d1 / (gamma[i] * p[i])
    movsd 32(%rsi), %xmm3
    mulsd 40(%rsi), %xmm3
    movapd %xmm0, %xmm4
    divsd %xmm3, %xmm4

    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd .LC_085(%rip), %xmm5
    subsd %xmm2, %xmm5
    divsd .LC_010(%rip), %xmm5
    minsd %xmm14, %xmm5
    pxor %xmm6, %xmm6
    maxsd %xmm6, %xmm5

    # Compress only when u[i+1] < u[i], equivalently u[i] > u[i+1].
    # Using "ja" also makes the unordered case take the non-compression path.
    movsd 8(%rsi), %xmm6
    ucomisd 64(%rsi), %xmm6
    ja .Lcompressed

    # f = 1, so flat[i] = min(1, f) = 1.
    movsd %xmm14, (%rdx)
    jmp .Lnext

.Lcompressed:
    # f = max(a, min(1, (0.75 - z) / 0.50))
    movsd .LC_075(%rip), %xmm7
    subsd %xmm4, %xmm7
    divsd .LC_050(%rip), %xmm7
    minsd %xmm14, %xmm7
    maxsd %xmm5, %xmm7

    # flat[i] = min(1, f)
    minsd %xmm14, %xmm7
    movsd %xmm7, (%rdx)

.Lnext:
    addq $56, %rsi
    addq $8, %rdx
    decq %rdi
    jne .Lloop

    ret
    .size ni_flattening, .-ni_flattening

    .section .note.GNU-stack,"",@progbits
