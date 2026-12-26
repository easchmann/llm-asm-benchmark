    .text
    .p2align 4
    .globl histogram
    .type histogram, @function
histogram:
    # R8 = current histogram pointer; RCX retains the histogram base.
    movq    %rcx, %r8
    vpxor   %ymm0, %ymm0, %ymm0

    # RAX = nbins / 4, the number of full 32-byte blocks.
    movq    %rdx, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lclear_tail

.Lclear_vector:
    vmovdqu %ymm0, (%r8)
    addq    $32, %r8
    decq    %rax
    jnz     .Lclear_vector

.Lclear_tail:
    # Clear the remaining nbins % 4 elements.
    andq    $3, %rdx
    jz      .Lcount

.Lclear_scalar:
    movq    $0, (%r8)
    addq    $8, %r8
    decq    %rdx
    jnz     .Lclear_scalar

.Lcount:
    # n >= 1, so no entry test is needed.
.Lcount_loop:
    movq    (%rsi), %rax
    incq    (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lcount_loop

    vzeroupper
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
