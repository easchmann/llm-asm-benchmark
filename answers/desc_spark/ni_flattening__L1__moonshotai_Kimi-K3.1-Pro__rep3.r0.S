    .section .rodata
    .p2align 4
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lone:
    .double 1.0
.Ltiny:
    .double 1.0e-99
.Lc085:
    .double 0.85
.Lc010:
    .double 0.10
.Lc075:
    .double 0.75
.Lc050:
    .double 0.50

    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    # r8 points to the seven-double state of cell i.
    movapd  .Labs_mask(%rip), %xmm15
    movsd   .Lone(%rip), %xmm14
    leaq    112(%rsi), %r8
    xorl    %eax, %eax

.Lloop:
    # Test u[i+1] < u[i], equivalently u[i] > u[i+1].
    # An unordered comparison also takes the non-compression path.
    movsd   8(%r8), %xmm0
    ucomisd 64(%r8), %xmm0
    jbe     .Lstore_one

    # xmm1 = d1 = abs(p[i+1] - p[i-1]).
    movsd   88(%r8), %xmm1
    subsd   -24(%r8), %xmm1
    andpd   %xmm15, %xmm1

    # xmm2 = d2 = abs(p[i+2] - p[i-2]).
    movsd   144(%r8), %xmm2
    subsd   -80(%r8), %xmm2
    andpd   %xmm15, %xmm2

    # xmm4 = b = d1 / max(d2, 1e-99).
    movsd   .Ltiny(%rip), %xmm3
    maxsd   %xmm2, %xmm3
    movapd  %xmm1, %xmm4
    divsd   %xmm3, %xmm4

    # xmm5 = a = max(0, min(1, (0.85-b)/0.10)).
    movsd   .Lc085(%rip), %xmm5
    subsd   %xmm4, %xmm5
    divsd   .Lc010(%rip), %xmm5
    minsd   %xmm14, %xmm5
    xorpd   %xmm6, %xmm6
    maxsd   %xmm6, %xmm5

    # xmm1 = z = d1 / (gamma[i] * p[i]).
    movsd   40(%r8), %xmm6
    mulsd   32(%r8), %xmm6
    divsd   %xmm6, %xmm1

    # xmm4 = min(1, (0.75-z)/0.50).
    movsd   .Lc075(%rip), %xmm4
    subsd   %xmm1, %xmm4
    divsd   .Lc050(%rip), %xmm4
    minsd   %xmm14, %xmm4

    # flat[i] = min(1, max(a, xmm4)).
    maxsd   %xmm4, %xmm5
    minsd   %xmm14, %xmm5
    movsd   %xmm5, (%rdx,%rax,8)
    jmp     .Lnext

.Lstore_one:
    movsd   %xmm14, (%rdx,%rax,8)

.Lnext:
    addq    $56, %r8
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lloop
    ret

    .size ni_flattening, .-ni_flattening
    .section .note.GNU-stack,"",@progbits
