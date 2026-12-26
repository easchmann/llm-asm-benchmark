    .text
    .globl dot
    .type dot, @function
dot:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xorl    %eax, %eax

.L16:
    leaq    16(%rax), %rcx
    cmpq    %rdi, %rcx
    ja      .L4
    vmovupd (%rsi,%rax,8), %ymm4
    vmovupd 32(%rsi,%rax,8), %ymm5
    vmovupd 64(%rsi,%rax,8), %ymm6
    vmovupd 96(%rsi,%rax,8), %ymm7
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
    vmulpd  32(%rdx,%rax,8), %ymm5, %ymm5
    vmulpd  64(%rdx,%rax,8), %ymm6, %ymm6
    vmulpd  96(%rdx,%rax,8), %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    movq    %rcx, %rax
    jmp     .L16

.L4:
    leaq    4(%rax), %rcx
    cmpq    %rdi, %rcx
    ja      .Lreduce
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    movq    %rcx, %rax
    jmp     .L4

.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Ltail:
    cmpq    %rdi, %rax
    jae     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
