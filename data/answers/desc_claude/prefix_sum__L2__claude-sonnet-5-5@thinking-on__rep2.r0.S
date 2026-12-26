    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorq    %rax, %rax          # running sum
    xorq    %rcx, %rcx          # index i
    movq    %rdi, %r8
    andq    $-2, %r8            # n rounded down to even
    jz      .Ltail
.Lloop:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    addq    8(%rsi,%rcx,8), %rax
    movq    %rax, 8(%rdx,%rcx,8)
    addq    $2, %rcx
    cmpq    %r8, %rcx
    jb      .Lloop
.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
.Ldone:
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
