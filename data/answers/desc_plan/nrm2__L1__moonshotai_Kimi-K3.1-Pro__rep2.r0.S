    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    # q = n / 4, r = n % 4
    movq    %rdi, %rcx
    shrq    $2, %rcx
    movq    %rdi, %rdx
    andq    $3, %rdx

    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %rcx, %rcx
    jz      .Lreduce

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lvector_loop

.Lreduce:
    # Sum the four accumulator lanes into XMM0's low double.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %rdx, %rdx
    jz      .Lfinish

    .p2align 4
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    decq    %rdx
    jnz     .Lscalar_loop

.Lfinish:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
