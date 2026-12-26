    .text
    .code64
    .globl nrm2
    .type nrm2, @function

nrm2:
    vpxor   %xmm0, %xmm0, %xmm0

.Lloop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lloop

    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

    .size nrm2, . - nrm2
