    .text
    .globl histogram
    .type histogram, @function
histogram:
    # Clear all nbins histogram counters.
    xorl    %eax, %eax
.Lclear_hist:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdx, %rax
    jl      .Lclear_hist

    # Count the n data values.
    xorl    %eax, %eax
.Lcount_data:
    movq    (%rsi,%rax,8), %r8
    addq    $1, (%rcx,%r8,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lcount_data

    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
