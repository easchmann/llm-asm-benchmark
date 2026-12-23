    .text
    .globl dot
    .type dot, @function
dot:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %rdi, %rcx
    shrq    $4, %rcx
    jz      .Lremaining

    .p2align 4
.Lloop16:
    vmovupd   (%rsi), %ymm4
    vmulpd    (%rdx), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0

    vmovupd   32(%rsi), %ymm5
    vmulpd    32(%rdx), %ymm5, %ymm5
    vaddpd    %ymm5, %ymm1, %ymm1

    vmovupd   64(%rsi), %ymm6
    vmulpd    64(%rdx), %ymm6, %ymm6
    vaddpd    %ymm6, %ymm2, %ymm2

    vmovupd   96(%rsi), %ymm7
    vmulpd    96(%rdx), %ymm7, %ymm7
    vaddpd    %ymm7, %ymm3, %ymm3

    addq    $128, %rsi
    addq    $128, %rdx
    decq    %rcx
    jnz     .Lloop16

.Lremaining:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    andq    $15, %rdi

    .p2align 4
.Lloop4:
    cmpq    $4, %rdi
    jb      .Lreduce

    vmovupd (%rsi), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    jmp     .Lloop4

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    testq   %rdi, %rdi
    jz      .Ldone

    .p2align 4
.Ltail:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ltail

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
