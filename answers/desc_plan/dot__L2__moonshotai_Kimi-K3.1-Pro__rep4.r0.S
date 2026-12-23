    .text
    .globl dot
    .type dot, @function
dot:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax

    movq    %rdi, %rcx
    andq    $-4, %rcx
    testq   %rcx, %rcx
    je      .Lreduce

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi, %rax, 8), %ymm1
    vmulpd  (%rdx, %rax, 8), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rcx, %rax
    jne     .Lvector_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    movq    %rcx, %rax
    cmpq    %rdi, %rax
    je      .Ldone

    .p2align 4
.Ltail_loop:
    vmovsd  (%rsi, %rax, 8), %xmm1
    vmulsd  (%rdx, %rax, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
