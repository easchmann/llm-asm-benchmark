.text
.globl histogram
.type histogram, @function
histogram:
    # Split nbins into four-bin vector blocks and a scalar remainder.
    movq    %rdx, %r8
    shrq    $2, %r8                 # r8 = nbins / 4
    movq    %rdx, %r10
    andq    $3, %r10                # r10 = nbins % 4

    movq    %rcx, %r9               # Current histogram-clearing pointer
    vpxor   %ymm0, %ymm0, %ymm0     # Four zeroed 64-bit bins
    xorl    %eax, %eax              # Zero for scalar clear stores

    testq   %r8, %r8
    jz      .Lclear_tail_test

.Lclear_vector_loop:
    vmovdqu %ymm0, (%r9)
    addq    $32, %r9
    decq    %r8
    jnz     .Lclear_vector_loop

.Lclear_tail_test:
    testq   %r10, %r10
    jz      .Lcount_loop

.Lclear_scalar_loop:
    movq    %rax, (%r9)
    addq    $8, %r9
    decq    %r10
    jnz     .Lclear_scalar_loop

    # n is at least 1, so the counting loop needs no initial zero check.
.Lcount_loop:
    movq    (%rsi), %rax            # rax = data value / bin index
    incq    (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lcount_loop

    vzeroupper
    ret

.size histogram, .-histogram
.section .note.GNU-stack,"",@progbits
