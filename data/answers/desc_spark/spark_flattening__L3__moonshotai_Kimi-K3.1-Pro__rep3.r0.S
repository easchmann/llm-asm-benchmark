        .text
        .p2align 4
        .globl  spark_flattening
        .type   spark_flattening, @function
spark_flattening:
        # %rdi = n, %rsi = q, %rdx = flat
        # %r8 points to cell j = i-1.  A cell occupies 7*8 = 56 bytes.
        movq    %rdi, %rcx              # number of output cells remaining
        leaq    112(%rsi), %r8          # q cell -1: 56*(-1+3) = 112

.Louter_loop:
        movsd   .Lone(%rip), %xmm7      # minimum of the three values
        movq    %r8, %r10               # current j
        movl    $3, %r11d               # j = i-1, i, i+1

.Linner_loop:
        # Test u[j+1] < u[j-1].  Offsets from the start of cell j:
        # u[j+1] = 56+8 = 64, u[j-1] = -56+8 = -48.
        movsd   64(%r10), %xmm4
        ucomisd -48(%r10), %xmm4
        jae     .Lnext_j                # value is 1, so minimum is unchanged

        # d = abs(p[j+1] - p[j-1]).
        # Pressure is at offset 32 within a cell.
        movsd   88(%r10), %xmm0         # p[j+1]
        subsd   -24(%r10), %xmm0        # p[j-1]
        andpd   .Labs_mask(%rip), %xmm0

        # beta denominator:
        # max(abs(p[j+2] - p[j-2]), 1e-99).
        movsd   144(%r10), %xmm1        # p[j+2]
        subsd   -80(%r10), %xmm1        # p[j-2]
        andpd   .Labs_mask(%rip), %xmm1
        maxsd   .Ltiny(%rip), %xmm1

        # xmm2 = beta = d / denominator.
        movsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2

        # xmm3 = z = d / (gamma[j] * p[j]).
        movsd   40(%r10), %xmm1         # gamma[j]
        mulsd   32(%r10), %xmm1         # gamma[j] * p[j]
        movsd   %xmm0, %xmm3
        divsd   %xmm1, %xmm3

        # a = clamp((0.85-beta)/0.1, 0, 1).
        movsd   .Lc085(%rip), %xmm4
        subsd   %xmm2, %xmm4
        divsd   .Lc010(%rip), %xmm4
        xorpd   %xmm6, %xmm6
        maxsd   %xmm6, %xmm4            # lower bound 0
        minsd   .Lone(%rip), %xmm4      # upper bound 1

        # b = min((0.75-z)/0.5, 1), with no lower clamp.
        movsd   .Lc075(%rip), %xmm5
        subsd   %xmm3, %xmm5
        divsd   .Lc050(%rip), %xmm5
        minsd   .Lone(%rip), %xmm5

        # value = max(a,b); accumulate the minimum over the three j's.
        maxsd   %xmm5, %xmm4
        minsd   %xmm4, %xmm7

.Lnext_j:
        addq    $56, %r10
        decl    %r11d
        jne     .Linner_loop

        movsd   %xmm7, (%rdx)
        addq    $8, %rdx
        addq    $56, %r8               # advance i by one cell
        decq    %rcx
        jne     .Louter_loop

        ret
        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .p2align 4
.Labs_mask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.Ltiny:
        .double 1.0e-99
.Lc085:
        .double 0.85
.Lc075:
        .double 0.75
.Lc050:
        .double 0.5
.Lc010:
        .double 0.1
.Lone:
        .double 1.0

        .section .note.GNU-stack,"",@progbits
