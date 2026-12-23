    .text
    .globl histogram
    .type histogram, @function
histogram:
    pxor    %xmm0, %xmm0
    xorl    %eax, %eax
    movq    %rdx, %r8
    movq    %rcx, %r9

.Lclear_pairs:
    cmpq    $2, %r8
    jb      .Lclear_tail
    movups  %xmm0, (%r9)
    addq    $16, %r9
    subq    $2, %r8
    jmp     .Lclear_pairs

.Lclear_tail:
    testq   %r8, %r8
    je      .Lcount
    movq    %rax, (%r9)

.Lcount:
    movq    (%rsi), %rax
    incq    (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %rdi
    jne     .Lcount
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
