    .text
    .globl histogram
    .type histogram, @function
histogram:
    # Zero hist, four 64-bit elements per iteration.
    vpxor   %xmm0, %xmm0, %xmm0
    movq    %rcx, %r8               # current output pointer
    movq    %rdx, %r9               # elements left to zero

    cmpq    $4, %r9
    jb      .Lzero_tail

    .p2align 4
.Lzero_vector:
    vmovdqu %ymm0, (%r8)
    addq    $32, %r8
    subq    $4, %r9
    cmpq    $4, %r9
    jae     .Lzero_vector

.Lzero_tail:
    testq   %r9, %r9
    jz      .Lzero_done

    .p2align 4
.Lzero_scalar:
    movq    $0, (%r8)
    addq    $8, %r8
    decq    %r9
    jnz     .Lzero_scalar

.Lzero_done:
    # Accumulate the histogram, processing four inputs per iteration.
    cmpq    $4, %rdi
    jb      .Lhist_tail

    .p2align 4
.Lhist_vector:
    movq    0(%rsi), %rax
    incq    (%rcx,%rax,8)
    movq    8(%rsi), %rax
    incq    (%rcx,%rax,8)
    movq    16(%rsi), %rax
    incq    (%rcx,%rax,8)
    movq    24(%rsi), %rax
    incq    (%rcx,%rax,8)

    addq    $32, %rsi
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lhist_vector

.Lhist_tail:
    testq   %rdi, %rdi
    jz      .Ldone

    .p2align 4
.Lhist_scalar:
    movq    (%rsi), %rax
    incq    (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lhist_scalar

.Ldone:
    vzeroupper
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
