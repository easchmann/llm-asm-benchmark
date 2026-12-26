    .section .rodata
    .p2align 4
.Labs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .p2align 3
.Lzero:
    .double 0.0
.Lone:
    .double 1.0
.Ltiny:
    .double 1.0e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Ldelta1:
    .double 0.09999999999999998
.Ldelta2:
    .double 0.5

    .text
    .p2align 4
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    movq    %rdi, %r10              # remaining output cells
    movq    %rdx, %r9               # current output pointer

    # rax points to the beginning of cell j.  Initially i = 0, j = -1,
    # whose cell begins at q + 7 * 8 * (-1 + 3) = q + 112.
    leaq    112(%rsi), %rax

.Lcell_loop:
    movsd   .Lone(%rip), %xmm8      # m = 1
    movl    $3, %ecx

.Lj_loop:
    # d1 = abs(p[j+1] - p[j-1])
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    andpd   .Labs_mask(%rip), %xmm0

    # d2 = abs(p[j+2] - p[j-2])
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   .Labs_mask(%rip), %xmm1

    # beta = d1 / max(d2, 1e-99)
    maxsd   .Ltiny(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    # f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
    movsd   .Lc085(%rip), %xmm3
    subsd   %xmm2, %xmm3
    divsd   .Ldelta1(%rip), %xmm3
    minsd   .Lone(%rip), %xmm3
    maxsd   .Lzero(%rip), %xmm3

    # Test u[j+1] < u[j-1], equivalently u[j-1] > u[j+1].
    # jbe also handles the unordered case as a false comparison.
    movsd   -48(%rax), %xmm4
    ucomisd 64(%rax), %xmm4
    jbe     .Ladvance_j             # otherwise f = 1, leaving m unchanged

    # z = d1 / (gamma[j] * p[j])
    movsd   40(%rax), %xmm5
    mulsd   32(%rax), %xmm5
    movapd  %xmm0, %xmm6
    divsd   %xmm5, %xmm6

    # f = max(f, min(1, (0.75 - z) / (0.75 - 0.25)))
    movsd   .Lc075(%rip), %xmm7
    subsd   %xmm6, %xmm7
    divsd   .Ldelta2(%rip), %xmm7
    minsd   .Lone(%rip), %xmm7
    maxsd   %xmm7, %xmm3

    # m = min(m, f)
    minsd   %xmm3, %xmm8

.Ladvance_j:
    addq    $56, %rax               # next cell j
    decl    %ecx
    jne     .Lj_loop

    movsd   %xmm8, (%r9)
    addq    $8, %r9

    # Three increments advanced rax by 168 bytes.  The next output cell
    # starts with j one cell later, so its initial pointer is 56 bytes
    # beyond the previous initial pointer.
    subq    $112, %rax
    decq    %r10
    jne     .Lcell_loop

    ret
    .size spark_flattening, .-spark_flattening

    .section .note.GNU-stack,"",@progbits
