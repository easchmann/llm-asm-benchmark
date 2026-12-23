    .globl dot
    .type dot, @function

dot:
    # %rdi = n, %rsi = x, %rdx = y
    # Returns result in %xmm0

    xorpd   %xmm0, %xmm0        # acc0 = 0.0
    xorpd   %xmm1, %xmm1        # acc1 = 0.0

    movq    %rdi, %rcx
    shrq    $1, %rcx            # rcx = n / 2 (number of 2-wide iterations)

    .align 4
.Lloop2:
    movsd   (%rsi), %xmm2        # x[2i]
    movsd   8(%rsi), %xmm3      # x[2i+1]
    movsd   (%rdx), %xmm4        # y[2i]
    movsd   8(%rdx), %xmm5      # y[2i+1]

    mulsd   %xmm4, %xmm2        # xmm2 = x[2i]   * y[2i]
    mulsd   %xmm5, %xmm3      # xmm3 = x[2i+1] * y[2i+1]

    addsd   %xmm2, %xmm0        # acc0 += x[2i]   * y[2i]
    addsd   %xmm3, %xmm1      # acc1 += x[2i+1] * y[2i+1]

    addq    $16, %rsi
    addq    $16, %rdx
    decq    %rcx
    jnz     .Lloop2

    # If n is odd, process the remaining element
    testq   $1, %rdi
    jz      .Ldone

    movsd   (%rsi), %xmm2
    movsd   (%rdx), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

.Ldone:
    addsd   %xmm1, %xmm0        # final sum
    ret
