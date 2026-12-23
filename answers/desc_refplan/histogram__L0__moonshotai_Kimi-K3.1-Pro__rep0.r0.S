    .text
    .globl histogram
    .type histogram, @function
histogram:
    # Clear all nbins counters.
    xorl    %eax, %eax
.Lclear_loop:
    cmpq    %rdx, %rax
    jge     .Lclear_done
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lclear_loop

.Lclear_done:
    # Count the n data values.
    xorl    %eax, %eax
.Lcount_loop:
    cmpq    %rdi, %rax
    jge     .Lcount_done
    movq    (%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
    incq    %rax
    jmp     .Lcount_loop

.Lcount_done:
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
