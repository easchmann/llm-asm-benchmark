    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    pushq   %r12
    pushq   %r13

    movq    %rdi, %r12
    movq    %rsi, %r13

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    cmpq    $16, %r12
    jl      .Lremainder

.Lmain:
    vmovupd (%r13), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%r13), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%r13), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%r13), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $128, %r13
    subq    $16, %r12
    cmpq    $16, %r12
    jge     .Lmain

.Lremainder:
    testq   %r12, %r12
    je      .Lsum

    vxorpd  %xmm4, %xmm4, %xmm4

.Lscalar:
    vmovsd  (%r13), %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    addq    $8, %r13
    decq    %r12
    jne     .Lscalar

    vmovlpd %xmm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

.Lsum:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vextractf128 $1, %ymm0, %xmm1
    vaddpd    %xmm1, %xmm0, %xmm0
    vshufpd   $1, %xmm0, %xmm0, %xmm1
    vaddsd    %xmm1, %xmm0, %xmm0

    vsqrtsd   %xmm0, %xmm0, %xmm0

    vzeroupper

    popq    %r13
    popq    %r12
    ret

    .size nrm2, .-nrm2
