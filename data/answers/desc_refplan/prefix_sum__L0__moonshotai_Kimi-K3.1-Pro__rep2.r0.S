    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              # running sum s = 0
    xorl    %ecx, %ecx              # element index i = 0

.Lloop:
    addq    (%rsi,%rcx,8), %rax     # s += a[i]
    movq    %rax, (%rdx,%rcx,8)     # out[i] = s
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop                  # n is at least 1

    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
