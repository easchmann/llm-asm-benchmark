    .text
    .globl histogram
    .type histogram, @function
    .p2align 4
histogram:
    /* Zero hist, four elements per iteration where possible. */
    pxor    %xmm0, %xmm0
    movq    %rcx, %r8
    movq    %rdx, %r9
    shrq    $2, %r9
    jz      .Lzero_tail

    .p2align 4
.Lzero_loop:
    movups  %xmm0, 0(%r8)
    movups  %xmm0, 16(%r8)
    addq    $32, %r8
    decq    %r9
    jnz     .Lzero_loop

.Lzero_tail:
    testq   $2, %rdx
    jz      .Lzero_last
    movups  %xmm0, (%r8)
    addq    $16, %r8

.Lzero_last:
    testq   $1, %rdx
    jz      .Lcount_setup
    movq    $0, (%r8)

.Lcount_setup:
    /* Process four data elements per iteration. */
    movq    %rdi, %r9
    shrq    $2, %r9
    jz      .Lcount_tail

    .p2align 4
.Lcount_loop:
    movq    0(%rsi), %rax
    movq    8(%rsi), %r8
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11

    incq    (%rcx,%rax,8)
    incq    (%rcx,%r8,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)

    addq    $32, %rsi
    decq    %r9
    jnz     .Lcount_loop

.Lcount_tail:
    andl    $3, %edi
    jz      .Ldone

    .p2align 4
.Lcount_tail_loop:
    movq    (%rsi), %rax
    incq    (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lcount_tail_loop

.Ldone:
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
