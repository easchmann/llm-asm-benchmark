    .globl nrm2
    .type nrm2, @function

nrm2:
    testq   %rdi, %rdi
    je      .Lzero

    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %xmm1, %xmm1, %xmm1

    movq    %rdi, %rcx
    shrq    $2, %rcx
    jz      .Ltail

.Lloop:
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm0, %ymm2
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lloop

.Ltail:
    movq    %rdi, %rcx
    andq    $3, %rcx
    jz      .Lhsum

.Ltail_loop:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm1, %xmm2
    addq    $8, %rsi
    decq    %rcx
    jnz     .Ltail_loop

.Lhsum:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd    %xmm2, %xmm0, %xmm0
    vshufpd   $1, %xmm0, %xmm0, %xmm2
    vaddsd    %xmm2, %xmm0, %xmm0

    vaddsd    %xmm1, %xmm0, %xmm0
    vsqrtsd   %xmm0, %xmm0, %xmm0
    ret

.Lzero:
    vpxor   %xmm0, %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
