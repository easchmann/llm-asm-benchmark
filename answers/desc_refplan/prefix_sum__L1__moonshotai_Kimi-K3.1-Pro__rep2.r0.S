    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorl    %ecx, %ecx              # i = 0
    xorl    %eax, %eax              # running sum = 0

.Lloop:
    movq    (%rsi,%rcx,8), %r8      # load a[i]
    addq    %r8, %rax               # sum += a[i] (wraps modulo 2^64)
    movq    %rax, (%rdx,%rcx,8)     # out[i] = sum
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
