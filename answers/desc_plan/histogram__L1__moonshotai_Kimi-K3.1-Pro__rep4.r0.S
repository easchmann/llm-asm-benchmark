    .text
    .globl histogram
    .type histogram, @function
histogram:
    # Split nbins into groups of four elements and a scalar remainder.
    movq    %rdx, %r8
    shrq    $2, %r8
    andq    $3, %rdx

    movq    %rcx, %r9
    vxorps  %ymm0, %ymm0, %ymm0

    testq   %r8, %r8
    je      .Lzero_tail

.Lzero_vector_loop:
    vmovups %ymm0, (%r9)
    addq    $32, %r9
    decq    %r8
    jne     .Lzero_vector_loop

.Lzero_tail:
    testq   %rdx, %rdx
    je      .Ldata_loop

.Lzero_scalar_loop:
    movq    $0, (%r9)
    addq    $8, %r9
    decq    %rdx
    jne     .Lzero_scalar_loop

    # n is at least one, so this loop executes at least once.
.Ldata_loop:
    movq    (%rsi), %rax
    addq    $8, %rsi
    incq    (%rcx,%rax,8)
    decq    %rdi
    jne     .Ldata_loop

    vzeroupper
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
