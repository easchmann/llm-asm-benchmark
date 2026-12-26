    .text
    .globl histogram
    .type histogram, @function
histogram:
    # Clear hist[0 .. nbins-1].
    xorl    %eax, %eax
.Lclear_test:
    cmpq    %rdx, %rax
    jge     .Lcount_init
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lclear_test

.Lcount_init:
    # Count each data value by incrementing its corresponding bin.
    xorl    %eax, %eax
.Lcount_test:
    cmpq    %rdi, %rax
    jge     .Ldone
    movq    (%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
    incq    %rax
    jmp     .Lcount_test

.Ldone:
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
