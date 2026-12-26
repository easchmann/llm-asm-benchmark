    .text
    .globl histogram
    .type histogram, @function
histogram:
    # Zero hist two elements at a time. Keep rcx pointing to its base.
    pxor    %xmm0, %xmm0
    movq    %rcx, %r9
    cmpq    $2, %rdx
    jb      .Lzero_tail

    .p2align 4
.Lzero_pairs:
    movdqu  %xmm0, (%r9)
    addq    $16, %r9
    subq    $2, %rdx
    cmpq    $2, %rdx
    jae     .Lzero_pairs

.Lzero_tail:
    testq   %rdx, %rdx
    je      .Lzero_done
    movq    $0, (%r9)

.Lzero_done:
    # Count four elements per iteration where possible.
    cmpq    $4, %rdi
    jb      .Lcount_tail

    .p2align 4
.Lcount_four:
    movq    0(%rsi), %r8
    movq    8(%rsi), %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11

    incq    (%rcx,%r8,8)
    incq    (%rcx,%r9,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)

    addq    $32, %rsi
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lcount_four

.Lcount_tail:
    testq   %rdi, %rdi
    je      .Ldone

    .p2align 4
.Lcount_one:
    movq    (%rsi), %r8
    addq    $8, %rsi
    incq    (%rcx,%r8,8)
    decq    %rdi
    jne     .Lcount_one

.Ldone:
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
