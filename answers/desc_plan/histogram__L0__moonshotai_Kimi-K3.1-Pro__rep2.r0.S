    .text
    .globl histogram
    .type histogram, @function
histogram:
    # Zero four bins per iteration where possible.
    vpxor   %ymm0, %ymm0, %ymm0
    movq    %rdx, %r8
    andq    $-4, %r8                # r8 = nbins rounded down to a multiple of 4
    xorl    %eax, %eax              # rax = b = 0

.Linit_vector:
    cmpq    %r8, %rax
    jae     .Linit_scalar
    vmovdqu %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Linit_vector

    # Initialize the remaining zero to three bins.
.Linit_scalar:
    cmpq    %rdx, %rax
    jae     .Lcount_setup
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Linit_scalar

.Lcount_setup:
    movq    %rdi, %r8               # r8 = n; n is at least 1

.Lcount:
    movq    (%rsi), %rax            # rax = data[i]
    incq    (%rcx,%rax,8)           # hist[data[i]]++
    addq    $8, %rsi
    decq    %r8
    jnz     .Lcount

    vzeroupper
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
