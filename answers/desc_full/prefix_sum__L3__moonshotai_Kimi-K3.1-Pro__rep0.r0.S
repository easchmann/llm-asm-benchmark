    .text
    .p2align 4
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              # running sum
    xorl    %ecx, %ecx              # element index

    movq    %rdi, %r8
    andq    $-4, %r8                # largest multiple of 4 <= n
    testq   %r8, %r8
    je      .Ltail_test

    .p2align 4
.Lloop4:
    addq    0(%rsi,%rcx,8), %rax
    movq    %rax, 0(%rdx,%rcx,8)
    addq    8(%rsi,%rcx,8), %rax
    movq    %rax, 8(%rdx,%rcx,8)
    addq    16(%rsi,%rcx,8), %rax
    movq    %rax, 16(%rdx,%rcx,8)
    addq    24(%rsi,%rcx,8), %rax
    movq    %rax, 24(%rdx,%rcx,8)

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jne     .Lloop4

.Ltail_test:
    cmpq    %rdi, %rcx
    je      .Ldone

    .p2align 4
.Ltail:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jne     .Ltail

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
