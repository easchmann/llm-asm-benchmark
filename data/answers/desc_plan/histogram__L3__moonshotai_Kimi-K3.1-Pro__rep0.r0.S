.text
.globl histogram
.type histogram, @function
histogram:
    /* i = 0; vector_limit = nbins rounded down to a multiple of 4. */
    xorl    %eax, %eax
    movq    %rdx, %r8
    andq    $-4, %r8

    /* Zero four bins per iteration. */
    vpxor   %ymm0, %ymm0, %ymm0
.Lclear_vector:
    cmpq    %r8, %rax
    jae     .Lclear_scalar
    vmovdqu %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lclear_vector

    /* Clear the remaining zero to three bins. */
.Lclear_scalar:
    cmpq    %rdx, %rax
    jae     .Lcount_setup
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lclear_scalar

    /* Count each data element with a scalar read-modify-write update. */
.Lcount_setup:
    xorl    %r9d, %r9d
.Lcount_loop:
    cmpq    %rdi, %r9
    jae     .Ldone
    movq    (%rsi,%r9,8), %rax
    incq    (%rcx,%rax,8)
    incq    %r9
    jmp     .Lcount_loop

.Ldone:
    vzeroupper
    ret
.size histogram, .-histogram

.section .note.GNU-stack,"",@progbits
