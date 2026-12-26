    .section .rodata
    .p2align 4
.Labsolute_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .p2align 3
.Lone:
    .double 1.0
.Ltiny:
    .double 1.0e-99
.Lconst_085:
    .double 0.85
.Lconst_010:
    .double 0.10
.Lconst_075:
    .double 0.75
.Lconst_050:
    .double 0.50

    .text
    .p2align 4
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    # r8 initially points to cell -2.  During iteration i it points to
    # cell i-2; each cell occupies 7 * 8 = 56 bytes.
    movq    %rsi, %r8
    movq    %rdi, %rcx

.Lloop:
    # Test q[i+1].x_velocity < q[i].x_velocity.
    movsd   120(%r8), %xmm0         # x-velocity of cell i
    ucomisd 176(%r8), %xmm0         # compare with cell i+1
    jbe     .Lassign_one

    # d = abs(pressure[i+1] - pressure[i-1]).
    movsd   200(%r8), %xmm0
    subsd   88(%r8), %xmm0
    andpd   .Labsolute_mask(%rip), %xmm0

    # Denominator for b:
    # max(abs(pressure[i+2] - pressure[i-2]), 1e-99).
    movsd   256(%r8), %xmm1
    subsd   32(%r8), %xmm1
    andpd   .Labsolute_mask(%rip), %xmm1
    maxsd   .Ltiny(%rip), %xmm1

    # xmm2 = b = d / denominator.
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    # xmm4 = z = d / (gamma[i] * pressure[i]).
    movsd   152(%r8), %xmm3
    mulsd   144(%r8), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4

    # xmm0 = clamp((0.85 - b) / 0.10, 0, 1).
    movsd   .Lconst_085(%rip), %xmm0
    subsd   %xmm2, %xmm0
    divsd   .Lconst_010(%rip), %xmm0
    xorpd   %xmm5, %xmm5
    maxsd   %xmm5, %xmm0
    minsd   .Lone(%rip), %xmm0

    # xmm1 = min((0.75 - z) / 0.50, 1).
    movsd   .Lconst_075(%rip), %xmm1
    subsd   %xmm4, %xmm1
    divsd   .Lconst_050(%rip), %xmm1
    minsd   .Lone(%rip), %xmm1

    # Take the larger value, then apply the final cap at 1.
    maxsd   %xmm1, %xmm0
    minsd   .Lone(%rip), %xmm0
    movsd   %xmm0, (%rdx)
    jmp     .Ladvance

.Lassign_one:
    movsd   .Lone(%rip), %xmm0
    movsd   %xmm0, (%rdx)

.Ladvance:
    addq    $56, %r8
    addq    $8, %rdx
    decq    %rcx
    jne     .Lloop

    ret
    .size ni_flattening, .-ni_flattening

    .section .note.GNU-stack,"",@progbits
