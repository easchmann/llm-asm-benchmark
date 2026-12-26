    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    movq 48(%rsp), %r10        # w
    movq 56(%rsp), %r11        # x
    movq 64(%rsp), %r12        # y
    movq 72(%rsp), %r13        # z
    movq %rdi, %r14
    shlq $3, %r14              # n*8

    # Loop 1
    movq %rsi, %rbp
    xorl %eax, %eax
1:
    vmovsd (%rdx,%rax,8), %xmm2
    vmovsd (%r8,%rax,8), %xmm3
    xorl %ebx, %ebx
2:
    vmulsd (%rcx,%rbx,8), %xmm2, %xmm4
    vaddsd (%rbp), %xmm4, %xmm4
    vmulsd (%r9,%rbx,8), %xmm3, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%rbp)
    addq $8, %rbp
    incq %rbx
    cmpq %rdi, %rbx
    jl 2b
    incq %rax
    cmpq %rdi, %rax
    jl 1b

    # Loop 2
    xorl %eax, %eax
3:
    vmovsd (%r11,%rax,8), %xmm2
    leaq (%rsi,%rax,8), %rbp
    xorl %ebx, %ebx
4:
    vmulsd (%rbp), %xmm1, %xmm4
    vmulsd (%r12,%rbx,8), %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    addq %r14, %rbp
    incq %rbx
    cmpq %rdi, %rbx
    jl 4b
    vmovsd %xmm2, (%r11,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jl 3b

    # Loop 3
    xorl %eax, %eax
5:
    vmovsd (%r11,%rax,8), %xmm2
    vaddsd (%r13,%rax,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r11,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jl 5b

    # Loop 4
    movq %rsi, %rbp
    xorl %eax, %eax
6:
    vmovsd (%r10,%rax,8), %xmm2
    xorl %ebx, %ebx
7:
    vmulsd (%rbp), %xmm0, %xmm4
    vmulsd (%r11,%rbx,8), %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    addq $8, %rbp
    incq %rbx
    cmpq %rdi, %rbx
    jl 7b
    vmovsd %xmm2, (%r10,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jl 6b

    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
