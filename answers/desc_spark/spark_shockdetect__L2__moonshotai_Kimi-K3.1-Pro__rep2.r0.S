    .section .rodata
    .p2align 3
.LC_half:
    .double 0.5
.LC_neg_tenth:
    .double -0.1
    .p2align 4
.LC_abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0

    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
spark_shockdetect:
    # Arguments:
    #   rdi  = n
    #   rsi  = q
    #   xmm0 = tiny
    #   rdx  = shock
    #
    # r8 points to the base of cell i-1 throughout the loop.
    # xmm3/xmm4 hold p_{i-1}/p_i.
    # xmm1/xmm2 hold c_{i-1}/c_i.

    movq    %rsi, %r8

    # Pressures of cells -1 and 0.
    movsd   32(%r8), %xmm3
    movsd   88(%r8), %xmm4

    # c_{-1} = sqrt(gamma * p / max(rho, tiny)).
    movsd   40(%r8), %xmm1
    mulsd   %xmm3, %xmm1
    movsd   0(%r8), %xmm15
    maxsd   %xmm0, %xmm15
    divsd   %xmm15, %xmm1
    sqrtsd  %xmm1, %xmm1

    # c_0.
    movsd   96(%r8), %xmm2
    mulsd   %xmm4, %xmm2
    movsd   56(%r8), %xmm15
    maxsd   %xmm0, %xmm15
    divsd   %xmm15, %xmm2
    sqrtsd  %xmm2, %xmm2

    .p2align 4
.Lloop:
    # Load p_{i+1} and compute c_{i+1}.  Cell i+1 starts at r8+112.
    movsd   144(%r8), %xmm6
    movsd   152(%r8), %xmm5
    mulsd   %xmm6, %xmm5
    movsd   112(%r8), %xmm15
    maxsd   %xmm0, %xmm15
    divsd   %xmm15, %xmm5
    sqrtsd  %xmm5, %xmm5

    # p_min = min(p_{i-1}, p_i, p_{i+1}).
    movapd  %xmm3, %xmm8
    minsd   %xmm4, %xmm8
    minsd   %xmm6, %xmm8

    # c_min = min(c_{i-1}, c_i, c_{i+1}).
    movapd  %xmm1, %xmm7
    minsd   %xmm2, %xmm7
    minsd   %xmm5, %xmm7

    # G = abs(0.5 * (p_{i+1} - p_{i-1})).
    movsd   %xmm6, %xmm9
    subsd   %xmm3, %xmm9
    mulsd   .LC_half(%rip), %xmm9
    andpd   .LC_abs_mask(%rip), %xmm9

    # xmm10 = 0.5 * p_min.
    movsd   %xmm8, %xmm10
    mulsd   .LC_half(%rip), %xmm10

    # D = 0.5 * (u_{i+1} - u_{i-1}).
    movsd   120(%r8), %xmm11
    subsd   8(%r8), %xmm11
    mulsd   .LC_half(%rip), %xmm11

    # xmm12 = -0.1 * c_min.
    movsd   %xmm7, %xmm12
    mulsd   .LC_neg_tenth(%rip), %xmm12

    # shock[i] = (G >= 0.5*p_min && D <= -0.1*c_min).
    xorl    %eax, %eax
    comisd  %xmm10, %xmm9
    jb      .Lstore
    comisd  %xmm11, %xmm12
    jb      .Lstore
    movl    $1, %eax

.Lstore:
    movq    %rax, (%rdx)

    # Shift the three-cell window one cell to the right.
    movapd  %xmm4, %xmm3
    movapd  %xmm6, %xmm4
    movapd  %xmm2, %xmm1
    movapd  %xmm5, %xmm2

    addq    $56, %r8
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop

    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .note.GNU-stack,"",@progbits
