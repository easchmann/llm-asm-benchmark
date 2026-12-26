    .file   "mm2.S"
    .globl  mm2
    .text
    .p2align 4

mm2:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %rbp

    movq    72(%rsp), %r11
    movq    80(%rsp), %rbp
    movq    88(%rsp), %r10

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    # STAGE 1
    xorl    %eax, %eax
.Ls1_i:
    xorl    %ebx, %ebx
.Ls1_j:
    xorl    %ecx, %ecx
    vxorpd  %xmm4, %xmm4, %xmm4
.Ls1_k:
    imulq   %r14, %rdx
    addq    %rcx, %rdx
    leaq    (%r9, %rdx, 8), %rdx
    vmovsd  (%rdx), %xmm2

    imulq   %r13, %rdx
    addq    %rbx, %rdx
    leaq    (%r11, %rdx, 8), %rdx
    vmovsd  (%rdx), %xmm3

    vmulpd  %xmm3, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm4, %xmm4

    incq    %rcx
    cmpq    %r14, %rcx
    jl      .Ls1_k

    vmulsd  %xmm0, %xmm4, %xmm4

    imulq   %r13, %rdx
    addq    %rbx, %rdx
    leaq    (%r8, %rdx, 8), %rdx
    vmovsd  %xmm4, (%rdx)

    incq    %rbx
    cmpq    %r13, %rbx
    jl      .Ls1_j

    incq    %rax
    cmpq    %r12, %rax
    jl      .Ls1_i

    # STAGE 2
    xorl    %eax, %eax
.Ls2_i:
    xorl    %ebx, %ebx
.Ls2_l:
    xorl    %ecx, %ecx
    vxorpd  %xmm4, %xmm4, %xmm4
.Ls2_j:
    imulq   %r13, %rdx
    addq    %rcx, %rdx
    leaq    (%r8, %rdx, 8), %rdx
    vmovsd  (%rdx), %xmm2

    imulq   %r15, %rdx
    addq    %rbx, %rdx
    leaq    (%rbp, %rdx, 8), %rdx
    vmovsd  (%rdx), %xmm3

    vmulpd  %xmm3, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm4, %xmm4

    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Ls2_j

    imulq   %r15, %rdx
    addq    %rbx, %rdx
    leaq    (%r10, %rdx, 8), %rdx
    vmovsd  (%rdx), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx)

    incq    %rbx
    cmpq    %r15, %rbx
    jl      .Ls2_l

    incq    %rax
    cmpq    %r12, %rax
    jl      .Ls2_i

    popq    %rbp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
