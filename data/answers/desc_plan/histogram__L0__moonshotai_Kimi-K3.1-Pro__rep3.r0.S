.text
.globl histogram
.type histogram, @function
histogram:
    # r8 = current hist pointer, r9 = elements remaining to zero
    movq    %rcx, %r8
    movq    %rdx, %r9
    vpxor   %ymm0, %ymm0, %ymm0

.Lzero_vector_test:
    cmpq    $4, %r9
    jb      .Lzero_tail_test
    vmovdqu %ymm0, (%r8)
    addq    $32, %r8
    subq    $4, %r9
    jmp     .Lzero_vector_test

.Lzero_tail_test:
    testq   %r9, %r9
    jz      .Lcount

.Lzero_tail:
    movq    $0, (%r8)
    addq    $8, %r8
    decq    %r9
    jnz     .Lzero_tail

.Lcount:
    # n >= 1, so this body-first loop executes exactly n times
    movq    (%rsi), %rax
    incq    (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lcount

    vzeroupper
    ret
.size histogram, .-histogram

.section .note.GNU-stack,"",@progbits
