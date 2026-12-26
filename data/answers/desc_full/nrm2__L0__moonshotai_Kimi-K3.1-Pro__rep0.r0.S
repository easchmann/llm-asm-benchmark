    .text
    .globl nrm2
    .type nrm2, @function
    .p2align 4
nrm2:
    # rdi = n, rsi = x
    xorpd   %xmm0, %xmm0          # s = 0.0

.Lloop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1          # x[i] * x[i]
    addsd   %xmm1, %xmm0          # s += x[i] * x[i]

    addq    $8, %rsi
    decq    %rdi
    jne     .Lloop

    sqrtsd  %xmm0, %xmm0          # return sqrt(s)
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
