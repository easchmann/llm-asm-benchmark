    .text
    .globl dot
    .type dot, @function
dot:
    # Accumulators and element index.
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xorl    %eax, %eax

    # RCX = n rounded down to a multiple of 16.
    # R8  = n rounded down to a multiple of 4.
    movq    %rdi, %rcx
    andq    $-16, %rcx
    movq    %rdi, %r8
    andq    $-4, %r8

    # Process 16 elements per iteration.
.Lloop16:
    cmpq    %rcx, %rax
    jge     .Lloop4

    vmovupd   (%rsi, %rax, 8), %ymm4
    vmovupd   (%rdx, %rax, 8), %ymm5
    vmulpd   %ymm5, %ymm4, %ymm4
    vaddpd   %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi, %rax, 8), %ymm4
    vmovupd 32(%rdx, %rax, 8), %ymm5
    vmulpd   %ymm5, %ymm4, %ymm4
    vaddpd   %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi, %rax, 8), %ymm4
    vmovupd 64(%rdx, %rax, 8), %ymm5
    vmulpd   %ymm5, %ymm4, %ymm4
    vaddpd   %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi, %rax, 8), %ymm4
    vmovupd 96(%rdx, %rax, 8), %ymm5
    vmulpd   %ymm5, %ymm4, %ymm4
    vaddpd   %ymm4, %ymm3, %ymm3

    addq    $16, %rax
    jmp     .Lloop16

    # Process any remaining complete groups of four elements.
.Lloop4:
    cmpq    %r8, %rax
    jge     .Lreduce

    vmovupd (%rsi, %rax, 8), %ymm4
    vmovupd (%rdx, %rax, 8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $4, %rax
    jmp     .Lloop4

    # Combine the accumulators, then reduce their four double lanes.
.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Handle the final zero to three elements.
.Ltail:
    cmpq    %rdi, %rax
    jge     .Ldone

    vmovsd  (%rsi, %rax, 8), %xmm4
    vmovsd  (%rdx, %rax, 8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    incq    %rax
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
