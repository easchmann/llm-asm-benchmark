    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    movq    %rdi, %rcx
    movq    %rsi, %rdx

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    cmpq    $16, %rcx
    jb      .Lcombine

    .p2align 4
.Lloop16:
    vmovupd   0(%rdx), %ymm4
    vmovupd  32(%rdx), %ymm5
    vmovupd  64(%rdx), %ymm6
    vmovupd  96(%rdx), %ymm7

    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %rdx
    subq    $16, %rcx
    cmpq    $16, %rcx
    jae     .Lloop16

.Lcombine:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    cmpq    $4, %rcx
    jb      .Lreduce

    .p2align 4
.Lloop4:
    vmovupd (%rdx), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $32, %rdx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lloop4

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %rcx, %rcx
    jz      .Lsqrt

    .p2align 4
.Ltail:
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rdx
    decq    %rcx
    jnz     .Ltail

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
