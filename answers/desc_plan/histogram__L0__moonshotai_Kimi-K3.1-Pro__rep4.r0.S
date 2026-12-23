    .text
    .globl histogram
    .type histogram, @function
histogram:
    # ymm0 = four zero 64-bit bins.
    vpxor   %ymm0, %ymm0, %ymm0

    # Split nbins into groups of four and a remainder of 0..3.
    movq    %rdx, %rax
    shrq    $2, %rax
    andq    $3, %rdx
    movq    %rcx, %r8

    testq   %rax, %rax
    je      .Lclear_tail_check

.Lclear_vector_loop:
    vmovdqu %ymm0, (%r8)
    addq    $32, %r8
    decq    %rax
    jne     .Lclear_vector_loop

.Lclear_tail_check:
    xorl    %eax, %eax
    testq   %rdx, %rdx
    je      .Lcount_check

.Lclear_tail_loop:
    movq    %rax, (%r8)
    addq    $8, %r8
    decq    %rdx
    jne     .Lclear_tail_loop

.Lcount_check:
    testq   %rdi, %rdi
    je      .Ldone

.Lcount_loop:
    movq    (%rsi), %rax
    addq    $8, %rsi
    incq    (%rcx,%rax,8)
    decq    %rdi
    jne     .Lcount_loop

.Ldone:
    vzeroupper
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
