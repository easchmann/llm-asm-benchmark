    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              # running sum = 0
    xorl    %ecx, %ecx              # i = 0

.Lloop:
    addq    (%rsi,%rcx,8), %rax     # sum += a[i]
    movq    %rax, (%rdx,%rcx,8)     # out[i] = sum
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop                  # n >= 1, so the first iteration is safe

    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
