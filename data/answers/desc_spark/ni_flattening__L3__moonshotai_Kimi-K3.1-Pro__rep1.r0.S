    .text
    .p2align 4
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    # r8 points to the pressure of cell i-2, initially cell -2.
    # For the current i, the relevant offsets from r8 are:
    #   P(i-2) = 0, P(i-1) = 56, P(i) = 112,
    #   P(i+1) = 168, P(i+2) = 224,
    #   gamma(i) = 120, ux(i) = 88, ux(i+1) = 144.
    leaq    32(%rsi), %r8

.Lloop:
    # Compute only when ux(i+1) < ux(i); otherwise the result is 1.
    movsd   88(%r8), %xmm5
    ucomisd 144(%r8), %xmm5
    jbe     .Lset_one

    # d = abs(P(i+1) - P(i-1)).
    movsd   168(%r8), %xmm0
    subsd   56(%r8), %xmm0
    andpd   .Labs_mask(%rip), %xmm0

    # Denominator for b: max(abs(P(i+2) - P(i-2)), 1e-99).
    movsd   224(%r8), %xmm1
    subsd   (%r8), %xmm1
    andpd   .Labs_mask(%rip), %xmm1
    maxsd   .Ltiny(%rip), %xmm1

    # xmm2 = b = d / denominator.
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    # xmm4 = z = d / (gamma(i) * P(i)).
    movsd   112(%r8), %xmm3
    mulsd   120(%r8), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4

    # First candidate: clamp((0.85 - b) / 0.10, 0, 1).
    movsd   .Lc085(%rip), %xmm3
    subsd   %xmm2, %xmm3
    divsd   .Lc010(%rip), %xmm3
    xorpd   %xmm5, %xmm5
    maxsd   %xmm5, %xmm3
    minsd   .Lone(%rip), %xmm3

    # Second candidate: min((0.75 - z) / 0.50, 1).
    movsd   .Lc075(%rip), %xmm2
    subsd   %xmm4, %xmm2
    divsd   .Lc050(%rip), %xmm2
    minsd   .Lone(%rip), %xmm2

    # Take the larger candidate and apply the final cap at 1.
    maxsd   %xmm2, %xmm3
    minsd   .Lone(%rip), %xmm3
    movsd   %xmm3, (%rdx)
    jmp     .Lnext

.Lset_one:
    movsd   .Lone(%rip), %xmm3
    movsd   %xmm3, (%rdx)

.Lnext:
    addq    $56, %r8                # Advance by one seven-double cell.
    addq    $8, %rdx
    decq    %rdi
    jne     .Lloop
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 4
.Labs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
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
.Lone:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
