    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

spark_shockdetect:
    # rdi = n, rsi = q, xmm0 = tiny, rdx = shock
    # r8 points to cell i-1; cells i and i+1 follow at +56 and +112.
    movq    %rsi, %r8

.Lcell_loop:
    # Sound speed of cell i-1: sqrt(gamma*p / max(rho,tiny)).
    movsd   32(%r8), %xmm1          # p_{i-1}
    mulsd   40(%r8), %xmm1          # gamma_{i-1} * p_{i-1}
    movsd   0(%r8), %xmm2           # rho_{i-1}
    maxsd   %xmm0, %xmm2
    divsd   %xmm2, %xmm1
    sqrtsd  %xmm1, %xmm1            # c_{i-1}

    # Sound speed of cell i.
    movsd   88(%r8), %xmm3          # p_i
    mulsd   96(%r8), %xmm3          # gamma_i * p_i
    movsd   56(%r8), %xmm2          # rho_i
    maxsd   %xmm0, %xmm2
    divsd   %xmm2, %xmm3
    sqrtsd  %xmm3, %xmm3            # c_i

    # Sound speed of cell i+1.
    movsd   144(%r8), %xmm4         # p_{i+1}
    mulsd   152(%r8), %xmm4         # gamma_{i+1} * p_{i+1}
    movsd   112(%r8), %xmm2         # rho_{i+1}
    maxsd   %xmm0, %xmm2
    divsd   %xmm2, %xmm4
    sqrtsd  %xmm4, %xmm4            # c_{i+1}

    # xmm5 = 0.5 * min(p_{i-1}, p_i, p_{i+1}).
    movsd   32(%r8), %xmm5
    minsd   88(%r8), %xmm5
    minsd   144(%r8), %xmm5
    mulsd   .Lhalf(%rip), %xmm5

    # Replace c_{i-1} by -0.1 * min(c_{i-1}, c_i, c_{i+1}).
    minsd   %xmm3, %xmm1
    minsd   %xmm4, %xmm1
    mulsd   .Lnegative_tenth(%rip), %xmm1

    # xmm2 = D_i = 0.5 * (u_{i+1} - u_{i-1}).
    movsd   120(%r8), %xmm2
    subsd   8(%r8), %xmm2
    mulsd   .Lhalf(%rip), %xmm2

    # xmm3 = G_i = abs(0.5 * (p_{i+1} - p_{i-1})).
    movsd   144(%r8), %xmm3
    subsd   32(%r8), %xmm3
    mulsd   .Lhalf(%rip), %xmm3
    andpd   .Labs_mask(%rip), %xmm3

    # Require G_i >= 0.5*p_min and D_i <= -0.1*c_min.
    ucomisd %xmm5, %xmm3
    jb      .Lnot_shock
    ucomisd %xmm1, %xmm2
    ja      .Lnot_shock

    movq    $1, (%rdx)
    jmp     .Ladvance

.Lnot_shock:
    movq    $0, (%rdx)

.Ladvance:
    addq    $56, %r8
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lcell_loop

    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .p2align 3
.Lhalf:
    .double 0.5
.Lnegative_tenth:
    .double -0.1

    .p2align 4
.Labs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
