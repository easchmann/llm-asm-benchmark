    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $112, %rsp

    movq    %rdi, 0(%rsp)
    movq    %rsi, 8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rcx, 24(%rsp)
    movsd   %xmm0, 32(%rsp)
    movsd   %xmm1, 40(%rsp)
    movq    16(%rbp), %rax
    movq    %rax, 48(%rsp)
    movq    24(%rbp), %rax
    movq    %rax, 56(%rsp)
    movq    32(%rbp), %rax
    movq    %rax, 64(%rsp)
    movq    40(%rbp), %rax
    movq    %rax, 72(%rsp)
    movq    48(%rbp), %rax
    movq    %rax, 80(%rsp)

    # Loop 1
    movq    $0, 88(%rsp)
.Li1:
    movq    88(%rsp), %rcx
    cmpq    0(%rsp), %rcx
    jge     .Li1_end
    movq    $0, 96(%rsp)
.Lj1:
    movq    96(%rsp), %rax
    cmpq    8(%rsp), %rax
    jge     .Lj1_end
    pxor    %xmm0, %xmm0
    movq    $0, 104(%rsp)
.Lk1:
    movq    104(%rsp), %rcx
    cmpq    16(%rsp), %rcx
    jge     .Lk1_end
    movq    88(%rsp), %rax
    imulq   16(%rsp), %rax
    addq    104(%rsp), %rax
    movq    56(%rsp), %rdx
    movsd   (%rdx, %rax, 8), %xmm1
    movq    104(%rsp), %rax
    imulq   8(%rsp), %rax
    addq    96(%rsp), %rax
    movq    64(%rsp), %rdx
    movsd   (%rdx, %rax, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movq    104(%rsp), %rax
    incq    %rax
    movq    %rax, 104(%rsp)
    jmp     .Lk1
.Lk1_end:
    mulsd   32(%rsp), %xmm0
    movq    88(%rsp), %rax
    imulq   8(%rsp), %rax
    addq    96(%rsp), %rax
    movq    48(%rsp), %rdx
    movsd   %xmm0, (%rdx, %rax, 8)
    movq    96(%rsp), %rax
    incq    %rax
    movq    %rax, 96(%rsp)
    jmp     .Lj1
.Lj1_end:
    movq    88(%rsp), %rax
    incq    %rax
    movq    %rax, 88(%rsp)
    jmp     .Li1
.Li1_end:

    # Loop 2
    movq    $0, 88(%rsp)
.Li2:
    movq    88(%rsp), %rcx
    cmpq    0(%rsp), %rcx
    jge     .Li2_end
    movq    $0, 96(%rsp)
.Lj2:
    movq    96(%rsp), %rax
    cmpq    24(%rsp), %rax
    jge     .Lj2_end
    movq    88(%rsp), %rax
    imulq   24(%rsp), %rax
    addq    96(%rsp), %rax
    movq    80(%rsp), %rdx
    movsd   (%rdx, %rax, 8), %xmm0
    mulsd   40(%rsp), %xmm0
    movq    $0, 104(%rsp)
.Lk2:
    movq    104(%rsp), %rcx
    cmpq    8(%rsp), %rcx
    jge     .Lk2_end
    movq    88(%rsp), %rax
    imulq   8(%rsp), %rax
    addq    104(%rsp), %rax
    movq    48(%rsp), %rdx
    movsd   (%rdx, %rax, 8), %xmm1
    movq    104(%rsp), %rax
    imulq   24(%rsp), %rax
    addq    96(%rsp), %rax
    movq    72(%rsp), %rdx
    movsd   (%rdx, %rax, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movq    104(%rsp), %rax
    incq    %rax
    movq    %rax, 104(%rsp)
    jmp     .Lk2
.Lk2_end:
    movq    88(%rsp), %rax
    imulq   24(%rsp), %rax
    addq    96(%rsp), %rax
    movq    80(%rsp), %rdx
    movsd   %xmm0, (%rdx, %rax, 8)
    movq    96(%rsp), %rax
    incq    %rax
    movq    %rax, 96(%rsp)
    jmp     .Lj2
.Lj2_end:
    movq    88(%rsp), %rax
    incq    %rax
    movq    %rax, 88(%rsp)
    jmp     .Li2
.Li2_end:

    addq    $112, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm2, .-mm2
