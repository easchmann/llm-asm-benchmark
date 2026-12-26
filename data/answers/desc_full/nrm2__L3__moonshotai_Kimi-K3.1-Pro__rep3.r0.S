.text
.globl nrm2
.type nrm2, @function
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    cmpq    $16, %rdi
    jb      .Lreduce

.p2align 4
.Lloop16:
    vmovupd   0(%rsi), %ymm4
    vmulpd    %ymm4, %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0

    vmovupd  32(%rsi), %ymm4
    vmulpd    %ymm4, %ymm4, %ymm4
    vaddpd    %ymm4, %ymm1, %ymm1

    vmovupd  64(%rsi), %ymm4
    vmulpd    %ymm4, %ymm4, %ymm4
    vaddpd    %ymm4, %ymm2, %ymm2

    vmovupd  96(%rsi), %ymm4
    vmulpd    %ymm4, %ymm4, %ymm4
    vaddpd    %ymm4, %ymm3, %ymm3

    addq    $128, %rsi
    subq    $16, %rdi
    cmpq    $16, %rdi
    jae     .Lloop16

.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %rdi, %rdi
    jz      .Lsqrt

.p2align 4
.Ltail:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    decq    %rdi
    jne     .Ltail

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
.section .note.GNU-stack,"",@progbits
