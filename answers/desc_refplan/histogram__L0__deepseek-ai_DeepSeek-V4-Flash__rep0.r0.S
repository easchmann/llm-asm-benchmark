    .text
    .globl histogram
histogram:
    // Clear histogram
    xorl %eax, %eax
.Lclear_loop:
    cmpq %rdx, %rax
    jae .Lclear_done
    movq $0, (%rcx,%rax,8)
    incq %rax
    jmp .Lclear_loop
.Lclear_done:

    // Count occurrences
    xorl %eax, %eax
.Lcount_loop:
    cmpq %rdi, %rax
    jae .Lcount_done
    movq (%rsi,%rax,8), %r8
    incq (%rcx,%r8,8)
    incq %rax
    jmp .Lcount_loop
.Lcount_done:

    ret
