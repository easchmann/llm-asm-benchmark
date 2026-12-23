    .text
    .p2align 4
    .globl nrm2
    .type nrm2, @function
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %rdi, %rax
    cmpq    $16, %rax
    jl      .Lcombine

.Lloop16:
    vmovupd 0(%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm5
    vmulpd  %ymm5, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm6
    vmulpd  %ymm6, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm7
    vmulpd  %ymm7, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %rsi
    subq    $16, %rax
    cmpq    $16, %rax
    jge     .Lloop16

.Lcombine:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    cmpq    $4, %rax
    jl      .Lhorizontal

.Lloop4:
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $32, %rsi
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .Lloop4

.Lhorizontal:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %rax, %rax
    jz      .Lfinish

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    subq    $1, %rax
    jnz     .Lscalar_loop

.Lfinish:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
