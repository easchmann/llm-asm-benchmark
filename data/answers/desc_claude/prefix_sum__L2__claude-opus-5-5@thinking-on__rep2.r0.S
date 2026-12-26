    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
prefix_sum:
    xorl    %eax, %eax              # running sum = 0
    xorl    %ecx, %ecx              # i = 0
    movq    %rdi, %r8
    andq    $-4, %r8                # r8 = n rounded down to multiple of 4
    testq   %r8, %r8
    jle     .Ltail

    .p2align 4
.Lloop4:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    addq    8(%rsi,%rcx,8), %rax
    movq    %rax, 8(%rdx,%rcx,8)
    addq    16(%rsi,%rcx,8), %rax
    movq    %rax, 16(%rdx,%rcx,8)
    addq    24(%rsi,%rcx,8), %rax
    movq    %rax, 24(%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %r8, %rcx
    jl      .Lloop4

.Ltail:
    cmpq    %rdi, %rcx
    jge     .Ldone
.Ltail_loop:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Ltail_loop

.Ldone:
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
