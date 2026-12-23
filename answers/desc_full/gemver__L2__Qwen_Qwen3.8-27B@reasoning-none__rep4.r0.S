    .text
    .globl gemver
    .p2align 4

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    movsd   %xmm0, -8(%rsp)
    movsd   %xmm1, -16(%rsp)
    movq    16(%rbp), %r14
    movq    24(%rbp), %r15
    movq    32(%rbp), %r12
    movq    40(%rbp), %rbx
    
    testq   %rdi, %rdi
    jne     .Lstart
    
.Ldone:
    addq    $56, %rsp
    popq    %rbp
    ret

.Lstart:
    movq    %rdi, %r13
    xorl    %r11d, %r11d
.Louter1:
    movsd   (%rdx,%r11,8), %xmm0
    movsd   (%r8,%r11,8), %xmm1
    movq    %r11, %rax
    imulq   %r13, %rax
    leaq    (%rsi, %rax, 8), %rax
    xorl    %r10d, %r10d
.Linner1:
    movsd   (%rcx,%r10,8), %xmm2
    movsd   (%r9,%r10,8), %xmm3
    mulsd   %xmm2, %xmm0
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0
    addsd   %xmm0, (%rax,%r10,8)
    movsd   (%rdx,%r11,8), %xmm0
    movsd   (%r8,%r11,8), %xmm1
    incq    %r10
    cmpq    %r13, %r10
    jl      .Linner1
    incq    %r11
    cmpq    %r13, %r11
    jl      .Louter1
    
    xorl    %r11d, %r11d
.Louter2:
    pxor    %xmm0, %xmm0
    xorl    %r10d, %r10d
.Linner2:
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    leaq    (%rsi, %rax, 8), %rax
    movsd   (%rax), %xmm1
    movsd   (%r12,%r10,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r10
    cmpq    %r13, %r10
    jl      .Linner2
    movsd   -16(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rbx,%r11,8), %xmm2
    addsd   %xmm2, %xmm1
    addsd   %xmm1, (%r15,%r11,8)
    incq    %r11
    cmpq    %r13, %r11
    jl      .Louter2
    
    xorl    %r11d, %r11d
.Louter3:
    movq    %r11, %rax
    imulq   %r13, %rax
    leaq    (%rsi, %rax, 8), %rax
    pxor    %xmm0, %xmm0
    xorl    %r10d, %r10d
.Linner3:
    movsd   (%rax,%r10,8), %xmm1
    movsd   (%r15,%r10,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r10
    cmpq    %r13, %r10
    jl      .Linner3
    movsd   -8(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, (%r14,%r11,8)
    incq    %r11
    cmpq    %r13, %r11
    jl      .Louter3
    
    jmp     .Ldone

    .size gemver, .-gemver
