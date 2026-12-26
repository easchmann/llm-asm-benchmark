    .text
    .p2align 4
    .globl nrm2
    .type nrm2, @function
nrm2:
    # Accumulate four squares at a time in the lanes of ymm0.
    vxorpd  %ymm0, %ymm0, %ymm0

    cmpq    $4, %rdi
    jb      .Lreduce

.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rsi
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lvector_loop

.Lreduce:
    # Sum the four vector lanes into the low double of xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Process the remaining zero to three elements.
    testq   %rdi, %rdi
    je      .Lfinish

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    decq    %rdi
    jne     .Lscalar_loop

.Lfinish:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
