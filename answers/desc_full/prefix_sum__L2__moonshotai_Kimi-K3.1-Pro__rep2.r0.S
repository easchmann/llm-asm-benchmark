    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              # running sum
    xorl    %ecx, %ecx              # element index

    .p2align 4
.Lprefix_sum_loop:
    addq    (%rsi,%rcx,8), %rax     # sum += a[index]
    movq    %rax, (%rdx,%rcx,8)     # out[index] = sum
    incq    %rcx
    cmpq    %rcx, %rdi
    jne     .Lprefix_sum_loop

    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
