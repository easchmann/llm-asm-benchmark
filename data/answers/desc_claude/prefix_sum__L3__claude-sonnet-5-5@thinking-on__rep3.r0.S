    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax          # running sum
    xorl    %ecx, %ecx          # index
    movq    %rdi, %r8
    andq    $-2, %r8            # n rounded down to even
    jz      .Ltail
.Lloop2:
    movq    (%rsi,%rcx,8), %r9
    movq    8(%rsi,%rcx,8), %r10
    addq    %r9, %rax
    movq    %rax, (%rdx,%rcx,8)
    addq    %r10, %rax
    movq    %rax, 8(%rdx,%rcx,8)
    addq    $2, %rcx
    cmpq    %r8, %rcx
    jb      .Lloop2
.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
.Ldone:
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
