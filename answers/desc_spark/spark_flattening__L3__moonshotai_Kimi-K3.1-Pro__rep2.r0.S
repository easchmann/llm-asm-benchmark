    .text
    .p2align 4
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    # r8 points to cell j = i-1.  Initially i = 0, so j = -1,
    # whose density is at q + 2*56 bytes.
    leaq    112(%rsi), %r8

.Louter_loop:
    movq    %r8, %r9                # qj: start of cell j
    movsd   .Lone(%rip), %xmm7      # minimum of the three values
    movl    $3, %ecx                # j = i-1, i, i+1

.Linner_loop:
    # Test whether vx[j+1] < vx[j-1].  If not, this value is 1
    # and therefore cannot reduce the running minimum below 1.
    movsd   64(%r9), %xmm2          # vx[j+1]
    ucomisd -48(%r9), %xmm2         # compare with vx[j-1]
    jp      .Lvalue_done            # unordered: strict '<' is false
    jae     .Lvalue_done

    # xmm0 = abs(p[j+1] - p[j-1])
    movsd   88(%r9), %xmm0          # p[j+1]
    subsd   -24(%r9), %xmm0         # p[j-1]
    andpd   .Labs_mask(%rip), %xmm0

    # xmm1 = max(abs(p[j+2] - p[j-2]), 1e-99)
    movsd   144(%r9), %xmm1         # p[j+2]
    subsd   -80(%r9), %xmm1         # p[j-2]
    andpd   .Labs_mask(%rip), %xmm1
    maxsd   .Ltiny(%rip), %xmm1

    # xmm2 = beta = d / denominator
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    # xmm4 = z = d / (gamma[j] * p[j])
    movsd   32(%r9), %xmm3          # p[j]
    mulsd   40(%r9), %xmm3          # gamma[j]
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4

    # First expression: clamp((0.85-beta)/0.1, 0, 1).
    movsd   .Lp85(%rip), %xmm5
    subsd   %xmm2, %xmm5
    divsd   .Lp10(%rip), %xmm5
    xorpd   %xmm0, %xmm0
    maxsd   %xmm0, %xmm5
    minsd   .Lone(%rip), %xmm5

    # Second expression: min((0.75-z)/0.5, 1), with no lower clamp.
    movsd   .Lp75(%rip), %xmm6
    subsd   %xmm4, %xmm6
    divsd   .Lp50(%rip), %xmm6
    minsd   .Lone(%rip), %xmm6

    # Value for j, followed by the running minimum.
    maxsd   %xmm6, %xmm5
    minsd   %xmm5, %xmm7

.Lvalue_done:
    addq    $56, %r9                # next cell j
    decl    %ecx
    jne     .Linner_loop

    movsd   %xmm7, (%rdx)
    addq    $8, %rdx
    addq    $56, %r8                # next i advances its first j by one cell
    decq    %rdi
    jne     .Louter_loop

    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 4
.Labs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Ltiny:
    .double 1e-99
.Lone:
    .double 1.0
.Lp85:
    .double 0.85
.Lp10:
    .double 0.1
.Lp75:
    .double 0.75
.Lp50:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
