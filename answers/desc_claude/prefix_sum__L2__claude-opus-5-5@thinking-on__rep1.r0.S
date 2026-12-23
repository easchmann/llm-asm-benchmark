# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        xorl    %eax, %eax              # running sum
        xorl    %ecx, %ecx              # i = 0
        testq   %rdi, %rdi
        jle     .Ldone
        movq    %rdi, %r8
        andq    $-4, %r8                # n rounded down to multiple of 4

.Lloop4:
        cmpq    %r8, %rcx
        jae     .Ltail
        addq    (%rsi,%rcx,8), %rax
        movq    %rax, (%rdx,%rcx,8)
        addq    8(%rsi,%rcx,8), %rax
        movq    %rax, 8(%rdx,%rcx,8)
        addq    16(%rsi,%rcx,8), %rax
        movq    %rax, 16(%rdx,%rcx,8)
        addq    24(%rsi,%rcx,8), %rax
        movq    %rax, 24(%rdx,%rcx,8)
        addq    $4, %rcx
        jmp     .Lloop4

.Ltail:
        cmpq    %rdi, %rcx
        jae     .Ldone
        addq    (%rsi,%rcx,8), %rax
        movq    %rax, (%rdx,%rcx,8)
        incq    %rcx
        jmp     .Ltail

.Ldone:
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
