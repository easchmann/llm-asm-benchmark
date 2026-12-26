.text
.globl histogram
.type histogram, @function
histogram:
    # YMM0 = four zero 64-bit bins.
    vpxor   %ymm0, %ymm0, %ymm0
    movq    %rcx, %r9              # current hist pointer

.Lzero_vector:
    cmpq    $4, %rdx
    jb      .Lzero_tail
    vmovdqu %ymm0, (%r9)
    addq    $32, %r9
    subq    $4, %rdx
    jmp     .Lzero_vector

.Lzero_tail:
    testq   %rdx, %rdx
    je      .Lzero_done
    movq    $0, (%r9)
    addq    $8, %r9
    decq    %rdx
    jmp     .Lzero_tail

.Lzero_done:
    vzeroupper
    movq    %rdi, %r8              # number of data elements remaining

.Lcount_four:
    cmpq    $4, %r8
    jb      .Lcount_tail

    movq    0(%rsi), %rax
    incq    (%rcx,%rax,8)
    movq    8(%rsi), %rax
    incq    (%rcx,%rax,8)
    movq    16(%rsi), %rax
    incq    (%rcx,%rax,8)
    movq    24(%rsi), %rax
    incq    (%rcx,%rax,8)

    addq    $32, %rsi
    subq    $4, %r8
    jmp     .Lcount_four

.Lcount_tail:
    testq   %r8, %r8
    je      .Ldone
    movq    (%rsi), %rax
    incq    (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %r8
    jmp     .Lcount_tail

.Ldone:
    ret
.size histogram, .-histogram

.section .note.GNU-stack,"",@progbits
