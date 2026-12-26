    .text
    .globl dot
    .type dot, @function
dot:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    cmpq    $8, %rdi
    jl      .Lreduce
.Lloop8:
    vmovupd (%rsi), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%rsi), %ymm3
    vmulpd  32(%rdx), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %rdi
    cmpq    $8, %rdi
    jge     .Lloop8
.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    testq   %rdi, %rdi
    jle     .Ldone
.Ltail:
    vmovsd  (%rsi), %xmm2
    vmulsd  (%rdx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ltail
.Ldone:
    vzeroupper
    ret
    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
