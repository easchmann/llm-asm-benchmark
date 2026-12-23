    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # RDI = n, RSI = x, RAX = i
    xorl    %eax, %eax

    # RCX = n rounded down to a multiple of 16
    movq    %rdi, %rcx
    andq    $-16, %rcx

    # RDX = n rounded down to a multiple of 4
    movq    %rdi, %rdx
    andq    $-4, %rdx

    # Four independent vector accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

.Lloop16:
    cmpq    %rcx, %rax
    jge     .Lloop4_setup

    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $16, %rax
    jmp     .Lloop16

.Lloop4_setup:
    # Accumulators 1 and 2 are no longer needed independently.
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

.Lloop4:
    cmpq    %rdx, %rax
    jge     .Lreduce

    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $4, %rax
    jmp     .Lloop4

.Lreduce:
    # Add the upper 128-bit half to the lower half.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Add the two remaining doubles.
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail:
    cmpq    %rdi, %rax
    jge     .Lsqrt

    vmovsd  (%rsi,%rax,8), %xmm1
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
