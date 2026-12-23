    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              # running sum
    xorl    %ecx, %ecx              # index i

.Lprefix_sum_loop:
    addq    (%rsi,%rcx,8), %rax     # sum += a[i]
    movq    %rax, (%rdx,%rcx,8)     # out[i] = sum
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lprefix_sum_loop

    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
