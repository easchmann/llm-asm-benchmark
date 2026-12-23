    .text
    .globl histogram
    .type histogram, @function
histogram:
    # YMM0 = four zero 64-bit bins.
    vpxor   %ymm0, %ymm0, %ymm0

    # Q = nbins / 4, R = nbins % 4.
    movq    %rdx, %rax
    shrq    $2, %rax
    movq    %rdx, %r10
    andq    $3, %r10

    movq    %rcx, %r8
    testq   %rax, %rax
    je      .Lzero_tail_test

.Lzero_vector_loop:
    vmovdqu %ymm0, (%r8)
    addq    $32, %r8
    decq    %rax
    jne     .Lzero_vector_loop

.Lzero_tail_test:
    testq   %r10, %r10
    je      .Lcount_setup

.Lzero_tail_loop:
    movq    $0, (%r8)
    addq    $8, %r8
    decq    %r10
    jne     .Lzero_tail_loop

.Lcount_setup:
    movq    %rsi, %r8
    leaq    (%rsi,%rdi,8), %r9

    # n >= 1, so the loop always executes at least once.
.Lcount_loop:
    movq    (%r8), %r10
    addq    $1, (%rcx,%r10,8)
    addq    $8, %r8
    cmpq    %r9, %r8
    jne     .Lcount_loop

    vzeroupper
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
