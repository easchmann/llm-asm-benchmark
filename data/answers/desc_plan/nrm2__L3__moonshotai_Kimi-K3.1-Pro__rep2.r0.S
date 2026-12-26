    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # q = n / 4, r = n % 4
    movq    %rdi, %rax
    shrq    $2, %rax
    movq    %rdi, %rcx
    andq    $3, %rcx

    # Four-lane sum-of-squares accumulator.
    vxorpd  %ymm0, %ymm0, %ymm0

    testq   %rax, %rax
    jz      .Lreduce

.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rsi
    decq    %rax
    jnz     .Lvector_loop

.Lreduce:
    # Add the upper two accumulator lanes to the lower two.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Add the remaining high lane to the low lane.
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %rcx, %rcx
    jz      .Lfinish

.Ltail_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    decq    %rcx
    jnz     .Ltail_loop

.Lfinish:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
