    .section .rodata
    .p2align 4
.LC_abs_mask:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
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
.LC_one:
    .double 1.0

    .text
    .p2align 4
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    # rcx points to the seven doubles of the current cell i.
    leaq    112(%rsi), %rcx
    movq    %rdi, %rax

    movapd  .LC_abs_mask(%rip), %xmm8
    movsd   .LC_tiny(%rip), %xmm9
    movsd   .LC_085(%rip), %xmm10
    movsd   .LC_010(%rip), %xmm11
    movsd   .LC_075(%rip), %xmm12
    movsd   .LC_050(%rip), %xmm13
    movsd   .LC_one(%rip), %xmm14
    pxor    %xmm15, %xmm15

.Lloop:
    # Compute only when velocity[i+1] < velocity[i].  Comparing in the
    # opposite operand order also makes an unordered comparison select 1.
    movsd   8(%rcx), %xmm0              # x-velocity of cell i
    ucomisd 64(%rcx), %xmm0             # compare with cell i+1
    ja      .Lcompute

    movsd   %xmm14, (%rdx)
    jmp     .Lnext

.Lcompute:
    # d = abs(pressure[i+1] - pressure[i-1])
    movsd   88(%rcx), %xmm0
    subsd   -24(%rcx), %xmm0
    andpd   %xmm8, %xmm0

    # denominator for b =
    # max(abs(pressure[i+2] - pressure[i-2]), 1e-99)
    movsd   144(%rcx), %xmm1
    subsd   -80(%rcx), %xmm1
    andpd   %xmm8, %xmm1
    maxsd   %xmm9, %xmm1

    movapd  %xmm0, %xmm2                 # preserve d for z
    divsd   %xmm1, %xmm0                 # b

    # f1 = clamp((0.85 - b) / 0.10, 0, 1)
    movapd  %xmm10, %xmm3
    subsd   %xmm0, %xmm3
    divsd   %xmm11, %xmm3
    maxsd   %xmm15, %xmm3
    minsd   %xmm14, %xmm3

    # z = d / (gamma[i] * pressure[i])
    movsd   32(%rcx), %xmm4
    mulsd   40(%rcx), %xmm4
    divsd   %xmm4, %xmm2

    # f2 = min((0.75 - z) / 0.50, 1)
    movapd  %xmm12, %xmm4
    subsd   %xmm2, %xmm4
    divsd   %xmm13, %xmm4
    minsd   %xmm14, %xmm4

    # flat[i] = min(max(f1, f2), 1)
    maxsd   %xmm4, %xmm3
    minsd   %xmm14, %xmm3
    movsd   %xmm3, (%rdx)

.Lnext:
    addq    $56, %rcx                    # advance one q cell
    addq    $8, %rdx
    decq    %rax
    jnz     .Lloop
    ret

    .size   ni_flattening, .-ni_flattening
    .section .note.GNU-stack,"",@progbits
