    .text
    .p2align 4
    .globl nrm2
    .type nrm2, @function
nrm2:
    xorpd   %xmm0, %xmm0          /* s = 0.0 */
    testq   %rdi, %rdi
    jle     .Lsqrt
.Lloop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1          /* x[i] * x[i] */
    addsd   %xmm1, %xmm0          /* s += ... */
    addq    $8, %rsi
    subq    $1, %rdi
    jne     .Lloop
.Lsqrt:
    sqrtsd  %xmm0, %xmm0
    ret
    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
