    .text
    .globl dot
    .type dot, @function
dot:
    # q = n rounded down to a multiple of 4
    movq    %rdi, %rcx
    andq    $-4, %rcx

    # i = 0; clear the four vector accumulators
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0

    testq   %rcx, %rcx
    je      .Lreduce

.Lvector_loop:
    vmovupd (%rsi, %rax, 8), %ymm1
    vmovupd (%rdx, %rax, 8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvector_loop

.Lreduce:
    # Add lanes 2,3 to lanes 0,1.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Add the remaining high double to the low double.
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail_test:
    cmpq    %rdi, %rax
    jge     .Ldone

    vmovsd  (%rsi, %rax, 8), %xmm1
    vmovsd  (%rdx, %rax, 8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    jmp     .Ltail_test

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
