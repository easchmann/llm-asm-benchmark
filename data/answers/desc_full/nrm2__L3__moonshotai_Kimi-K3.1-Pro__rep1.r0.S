    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0       # four partial sums
    xorl    %eax, %eax                # element index

    movq    %rdi, %rdx
    andq    $-4, %rdx                 # number of elements in vector portion
    je      .Ltail

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Lvector_loop

    # Reduce the four vector lanes to one scalar sum.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail:
    cmpq    %rdi, %rax
    jae     .Lfinish
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltail

.Lfinish:
    vzeroupper
    sqrtsd  %xmm0, %xmm0
    ret
    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
