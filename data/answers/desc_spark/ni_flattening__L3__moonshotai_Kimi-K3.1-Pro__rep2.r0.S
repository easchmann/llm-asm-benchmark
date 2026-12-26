    .section .rodata
    .p2align 4
.LC_abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.LC_tiny:
    .double 1e-99
.LC_zero_85:
    .double 0.85
.LC_zero_75:
    .double 0.75
.LC_zero_10:
    .double 0.10
.LC_zero_50:
    .double 0.50
.LC_one:
    .double 1.0

    .text
    .globl ni_flattening
    .type ni_flattening, @function
    .p2align 4
ni_flattening:
    # System V arguments:
    #   rdi = n, rsi = q, rdx = flat
    #
    # rax points at cell i's density.  Each cell occupies 56 bytes,
    # and cell 0 starts at q + 2*56 = q + 112.
    leaq    112(%rsi), %rax

.Lloop:
    # Compute only when u[i+1] < u[i].
    movsd   8(%rax), %xmm0          # u[i]
    comisd  64(%rax), %xmm0         # compare u[i] with u[i+1]
    jbe     .Lset_one

    # d = abs(p[i+1] - p[i-1])
    movsd   88(%rax), %xmm0         # p[i+1]
    subsd   -24(%rax), %xmm0        # p[i-1]
    andpd   .LC_abs_mask(%rip), %xmm0

    # denominator = max(abs(p[i+2] - p[i-2]), 1e-99)
    movsd   144(%rax), %xmm1        # p[i+2]
    subsd   -80(%rax), %xmm1        # p[i-2]
    andpd   .LC_abs_mask(%rip), %xmm1
    maxsd   .LC_tiny(%rip), %xmm1

    # b = d / denominator
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    # f1 = clamp((0.85 - b) / 0.10, 0, 1)
    movsd   .LC_zero_85(%rip), %xmm3
    subsd   %xmm2, %xmm3
    divsd   .LC_zero_10(%rip), %xmm3
    xorpd   %xmm4, %xmm4
    maxsd   %xmm4, %xmm3
    minsd   .LC_one(%rip), %xmm3

    # z = d / (gamma[i] * p[i]), with d still in xmm0.
    movsd   40(%rax), %xmm1         # gamma[i]
    mulsd   32(%rax), %xmm1         # gamma[i] * p[i]
    divsd   %xmm1, %xmm0            # z

    # f2 = min((0.75 - z) / 0.50, 1)
    movsd   .LC_zero_75(%rip), %xmm1
    subsd   %xmm0, %xmm1
    divsd   .LC_zero_50(%rip), %xmm1
    minsd   .LC_one(%rip), %xmm1

    # flat[i] = min(max(f1, f2), 1)
    maxsd   %xmm1, %xmm3
    minsd   .LC_one(%rip), %xmm3
    jmp     .Lstore

.Lset_one:
    movsd   .LC_one(%rip), %xmm3

.Lstore:
    movsd   %xmm3, (%rdx)
    addq    $56, %rax
    addq    $8, %rdx
    decq    %rdi
    jne     .Lloop

    ret
    .size ni_flattening, .-ni_flattening

    .section .note.GNU-stack,"",@progbits
