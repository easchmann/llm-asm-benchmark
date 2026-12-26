    .text
    .globl dot
    .type dot, @function
    .size dot, .-dot

dot:
    movq    %rdi, %rcx            # rcx = n
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3

    movq    %rcx, %rax
    shrq    $4, %rax              # rax = n / 16

    .Lloop16:
    testq   %rax, %rax
    jz      .Ldone16

    vmovupd (%rsi), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm5
    vmulpd  32(%rdx), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm6
    vmulpd  64(%rdx), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm7
    vmulpd  96(%rdx), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %rsi
    addq    $128, %rdx
    subq    $16, %rcx
    decq    %rax
    jmp     .Lloop16

    .Ldone16:
    vxorps  %xmm8, %xmm8, %xmm8   # scalar accumulator = 0

    .Lscalar:
    testq   %rcx, %rcx
    jz      .Lreduce

    movsd   (%rsi), %xmm6
    mulsd   (%rdx), %xmm6
    addsd   %xmm6, %xmm8
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jmp     .Lscalar

    .Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm4
    vaddpd  %ymm3, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    vextractf128 $1, %ymm4, %xmm6
    vaddpd    %xmm6, %xmm4, %xmm4

    movhlps   %xmm4, %xmm6
    addsd     %xmm6, %xmm4

    addsd     %xmm8, %xmm4
    movsd     %xmm4, %xmm0
    ret
