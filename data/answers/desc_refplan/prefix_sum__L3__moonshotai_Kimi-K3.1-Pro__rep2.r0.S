    .text
    .p2align 4
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              # running sum = 0
    xorl    %ecx, %ecx              # i = 0

.Lprefix_sum_loop:
    addq    (%rsi,%rcx,8), %rax     # sum += a[i] (wraps modulo 2^64)
    movq    %rax, (%rdx,%rcx,8)     # out[i] = sum
    incq    %rcx                    # ++i
    cmpq    %rdi, %rcx
    jb      .Lprefix_sum_loop       # continue while i < n

    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
