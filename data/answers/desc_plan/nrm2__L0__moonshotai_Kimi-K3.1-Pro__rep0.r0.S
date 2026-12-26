    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
    movq    %rdi, %rcx
    andq    $-4, %rcx

    cmpq    %rcx, %rax
    je      .Lreduce

.Lvector_loop:
    vmovupd (%rsi, %rax, 8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rcx, %rax
    jne     .Lvector_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    movq    %rcx, %rax
.Ltail_test:
    cmpq    %rdi, %rax
    jge     .Ldone

    vmovsd  (%rsi, %rax, 8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltail_test

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
    .size nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
