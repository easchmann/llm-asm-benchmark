    .text
    .globl histogram
    .type histogram, @function
# rdi=n, rsi=data, rdx=nbins, rcx=hist
histogram:
    # zero hist
    xorl    %eax, %eax
    movq    %rdx, %r8
    movq    %rcx, %r9
1:
    movq    $0, (%r9)
    addq    $8, %r9
    decq    %r8
    jnz     1b
    # count
    testq   %rdi, %rdi
    jle     3f
2:
    movq    (%rsi), %rax
    incq    (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %rdi
    jnz     2b
3:
    ret
    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
