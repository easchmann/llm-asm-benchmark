    .text
    .p2align 4
    .globl nrm2
    .type nrm2, @function
nrm2:
    # Four independent vector accumulators.
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %rdi, %rcx
    movq    %rdi, %rdx
    shrq    $4, %rcx              # number of 16-element blocks
    andq    $15, %rdx             # remaining element count
    testq   %rcx, %rcx
    jz      .Lcombine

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
    decq    %rcx
    jnz     .Lloop16

.Lcombine:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Process full four-element vectors from the remainder.
    cmpq    $4, %rdx
    jb      .Lreduce

    .p2align 4
.Lloop4:
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi
    subq    $4, %rdx
    cmpq    $4, %rdx
    jae     .Lloop4

.Lreduce:
    # Reduce four vector lanes to one scalar sum.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # At most three scalar elements remain.
    testq   %rdx, %rdx
    jz      .Lsqrt

.Lscalar:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    decq    %rdx
    jnz     .Lscalar

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
