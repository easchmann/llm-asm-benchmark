    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    xorl    %ecx, %ecx
    xorl    %eax, %eax

.Lloop:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rcx, %rdi
    jne     .Lloop

    ret

    .size   prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
