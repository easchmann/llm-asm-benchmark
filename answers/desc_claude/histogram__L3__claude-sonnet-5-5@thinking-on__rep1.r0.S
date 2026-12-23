    .text
    .globl histogram
    .type histogram, @function
histogram:
    # zero hist[0..nbins-1]
    xorl    %eax, %eax
    movq    %rcx, %r8
    movq    %rdx, %r9
    testq   %r9, %r9
    jle     .Lcount
.Lzero:
    movq    %rax, (%r8)
    addq    $8, %r8
    decq    %r9
    jnz     .Lzero

.Lcount:
    testq   %rdi, %rdi
    jle     .Ldone
    movq    %rdi, %r8
    shrq    $2, %r8            # number of 4-element groups
    jz      .Ltail
.Lloop4:
    movq    (%rsi), %rax
    movq    8(%rsi), %rdx
    movq    16(%rsi), %r9
    movq    24(%rsi), %r10
    incq    (%rcx,%rax,8)
    incq    (%rcx,%rdx,8)
    incq    (%rcx,%r9,8)
    incq    (%rcx,%r10,8)
    addq    $32, %rsi
    decq    %r8
    jnz     .Lloop4
.Ltail:
    andq    $3, %rdi
    jz      .Ldone
.Lloop1:
    movq    (%rsi), %rax
    incq    (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lloop1
.Ldone:
    ret
    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
