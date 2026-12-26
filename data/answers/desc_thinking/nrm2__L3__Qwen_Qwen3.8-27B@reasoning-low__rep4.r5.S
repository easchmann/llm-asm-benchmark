    .text
    .globl    nrm2
    .type     nrm2, @function

nrm2:
    vpxor     %xmm0, %xmm0, %xmm0
    movq      %rdi, %rcx

.Lloop:
    vmovsd    (%rsi, %rcx, 8), %xmm1
    vmulsd    %xmm1, %xmm1, %xmm1
    vaddsd    %xmm1, %xmm0, %xmm0
    decq      %rcx
    jnz       .Lloop

    vsqrtsd   %xmm0, %xmm0, %xmm0
    ret

    .size     nrm2, .-nrm2
