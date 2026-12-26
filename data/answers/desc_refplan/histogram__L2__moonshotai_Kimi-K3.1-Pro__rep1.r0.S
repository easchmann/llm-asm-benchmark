    .text
    .globl histogram
    .type histogram, @function
    .p2align 4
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
    # Count occurrences of each value in data.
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
