    .text
    .globl histogram
    .type histogram, @function
    .p2align 4
histogram:
    /* Compute end pointers before repurposing any argument registers. */
    leaq    (%rsi,%rdi,8), %r11       /* data_end = data + n */
    leaq    (%rcx,%rdx,8), %r10       /* hist_end = hist + nbins */

    /* vector_end = hist + 4 * floor(nbins / 4) elements. */
    andq    $-4, %rdx
    leaq    (%rcx,%rdx,8), %r9

    movq    %rcx, %r8                 /* current hist pointer */
    xorl    %eax, %eax                /* zero for scalar stores */
    vpxor   %ymm0, %ymm0, %ymm0       /* zero for vector stores */

    /* Clear groups of four bins. */
    cmpq    %r9, %r8
    je      .Lclear_tail_test
    .p2align 4
.Lclear_vector_loop:
    vmovdqu %ymm0, (%r8)
    addq    $32, %r8
    cmpq    %r9, %r8
    jne     .Lclear_vector_loop

    /* Clear the remaining zero to three bins. */
.Lclear_tail_test:
    cmpq    %r10, %r8
    je      .Laccumulate_test
    .p2align 4
.Lclear_tail_loop:
    movq    %rax, (%r8)
    addq    $8, %r8
    cmpq    %r10, %r8
    jne     .Lclear_tail_loop

    /* Accumulate one data element per iteration. */
.Laccumulate_test:
    cmpq    %r11, %rsi
    je      .Ldone
    .p2align 4
.Laccumulate_loop:
    movq    (%rsi), %rax
    incq    (%rcx,%rax,8)
    addq    $8, %rsi
    cmpq    %r11, %rsi
    jne     .Laccumulate_loop

.Ldone:
    vzeroupper
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
