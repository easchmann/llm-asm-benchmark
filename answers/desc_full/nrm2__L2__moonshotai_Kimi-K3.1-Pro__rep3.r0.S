    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0       # Four vector accumulators in one register
    xorl    %eax, %eax                # i = 0

    movq    %rdi, %rdx
    andq    $-4, %rdx                 # Number of elements in full 4-wide blocks
    je      .Lreduce

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi, %rax, 8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Lvector_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       # Add the two 128-bit halves
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0       # Add the two remaining lanes

    .p2align 4
.Ltail:
    cmpq    %rdi, %rax
    jae     .Lsqrt
    vmovsd  (%rsi, %rax, 8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltail

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
