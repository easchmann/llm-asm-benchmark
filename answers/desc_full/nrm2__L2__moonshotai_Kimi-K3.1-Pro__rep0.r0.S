.text
.globl nrm2
.type nrm2, @function

nrm2:
    # Four independent accumulators for 16 doubles per iteration.
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    cmpq    $16, %rdi
    jb      .Ltail_vectors

    .p2align 4
.Lloop16:
    vmovupd   0(%rsi), %ymm4
    vmulpd    %ymm4, %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0

    vmovupd   32(%rsi), %ymm4
    vmulpd    %ymm4, %ymm4, %ymm4
    vaddpd    %ymm4, %ymm1, %ymm1

    vmovupd   64(%rsi), %ymm4
    vmulpd    %ymm4, %ymm4, %ymm4
    vaddpd    %ymm4, %ymm2, %ymm2

    vmovupd   96(%rsi), %ymm4
    vmulpd    %ymm4, %ymm4, %ymm4
    vaddpd    %ymm4, %ymm3, %ymm3

    addq    $128, %rsi
    subq    $16, %rdi
    cmpq    $16, %rdi
    jae     .Lloop16

.Ltail_vectors:
    cmpq    $4, %rdi
    jb      .Lreduce

    .p2align 4
.Lloop4:
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $32, %rsi
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lloop4

.Lreduce:
    # Combine the accumulators, then horizontally sum four doubles.
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # At most three elements remain.
    testq   %rdi, %rdi
    jz      .Lfinish

    .p2align 4
.Lscalar:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    decq    %rdi
    jnz     .Lscalar

.Lfinish:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
.section .note.GNU-stack,"",@progbits
