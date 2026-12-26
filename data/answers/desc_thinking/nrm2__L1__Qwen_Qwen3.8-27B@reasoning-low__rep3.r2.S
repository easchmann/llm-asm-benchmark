    .text
    .code64
    .globl nrm2
    .type nrm2, @function
    .size nrm2, . - nrm2

nrm2:
    movq    %rdi, %rax
    shrq    $2, %rax
    movq    %rdi, %rcx
    andq    $3, %rcx

    vpxor   %ymm0, %ymm0, %ymm0

.Lavx_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    addq    $32, %rsi
    decq    %rax
    jnz     .Lavx_loop

    vextractf128 $1, %ymm0, %xmm1
    vaddpd    %xmm0, %xmm1, %xmm0
    movhlps   %xmm0, %xmm1
    vaddpd    %xmm0, %xmm1, %xmm0

    testq   %rcx, %rcx
    jz      .Ldone
.Lscalar_loop:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm0
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
