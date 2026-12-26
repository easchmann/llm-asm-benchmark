    .text
    .p2align 4
    .globl nrm2
    .type nrm2, @function
nrm2:
    # Four independent vector accumulators.
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorl    %eax, %eax              # element index
    movq    %rdi, %rcx
    andq    $-16, %rcx              # end of 16-element blocks
    je      .Lafter16

    .p2align 4
.Lloop16:
    vmovupd   0(%rsi,%rax,8), %ymm4
    vmovupd  32(%rsi,%rax,8), %ymm5
    vmovupd  64(%rsi,%rax,8), %ymm6
    vmovupd  96(%rsi,%rax,8), %ymm7

    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lloop16

.Lafter16:
    # Process complete four-element vectors until fewer than four remain.
    movq    %rdi, %rdx
    andq    $-4, %rdx
    cmpq    %rdx, %rax
    jae     .Lreduce

    .p2align 4
.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Lloop4

.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Add the high and low 128-bit halves, then the two doubles.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # At most three scalar elements remain.
    cmpq    %rdi, %rax
    jae     .Lsqrt

.Ltail:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Ltail

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
