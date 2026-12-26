    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              # running sum = 0
    xorl    %ecx, %ecx              # i = 0

.Lloop:
    movq    (%rsi,%rcx,8), %r8      # load a[i]
    addq    %r8, %rax               # inclusive running sum
    movq    %rax, (%rdx,%rcx,8)     # store out[i]
    incq    %rcx
    cmpq    %rdi, %rcx
    jne     .Lloop

    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
