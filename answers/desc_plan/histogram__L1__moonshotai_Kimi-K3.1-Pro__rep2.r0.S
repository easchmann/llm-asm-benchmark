.text
.globl histogram
.type histogram, @function
histogram:
    vxorps  %ymm0, %ymm0, %ymm0

    # Set up vector and scalar counts for zeroing hist.
    movq    %rcx, %r8
    movq    %rdx, %r9
    shrq    $2, %r9              # r9 = nbins / 4
    movq    %rdx, %r10
    andq    $3, %r10             # r10 = nbins % 4

    testq   %r9, %r9
    je      .Lzero_tail

.Lzero_vectors:
    vmovdqu %ymm0, (%r8)
    addq    $32, %r8
    decq    %r9
    jne     .Lzero_vectors

.Lzero_tail:
    xorl    %eax, %eax
    testq   %r10, %r10
    je      .Lprocess_data

.Lzero_scalars:
    movq    %rax, (%r8)
    addq    $8, %r8
    decq    %r10
    jne     .Lzero_scalars

.Lprocess_data:
    # n >= 1, so this loop always executes at least once.
    movq    (%rsi), %rax
    incq    (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %rdi
    jne     .Lprocess_data

    vzeroupper
    ret
.size histogram, .-histogram

.section .note.GNU-stack,"",@progbits
