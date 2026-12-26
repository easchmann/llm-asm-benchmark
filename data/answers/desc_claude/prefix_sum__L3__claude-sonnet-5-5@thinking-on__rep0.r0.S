    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xorq    %rax, %rax          # running sum
    xorq    %rcx, %rcx          # index
    movq    %rdi, %r8
    andq    $-2, %r8            # n rounded down to even
    jz      2f
1:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    addq    8(%rsi,%rcx,8), %rax
    movq    %rax, 8(%rdx,%rcx,8)
    addq    $2, %rcx
    cmpq    %r8, %rcx
    jb      1b
2:
    cmpq    %rdi, %rcx
    jae     3f
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
3:
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
