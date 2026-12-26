    .text
    .globl histogram
    .type histogram, @function
histogram:
    pxor    %xmm0, %xmm0

    # R8 = nbins rounded down to an even number.
    movq    %rdx, %r8
    andq    $-2, %r8
    xorl    %eax, %eax

    # Clear hist two elements at a time.
    cmpq    %r8, %rax
    je      .Lclear_tail
.Lclear_loop:
    movdqu  %xmm0, (%rcx,%rax,8)
    addq    $2, %rax
    cmpq    %r8, %rax
    jne     .Lclear_loop

.Lclear_tail:
    # Exactly one element remains when nbins is odd.
    cmpq    %rdx, %rax
    je      .Lclear_done
    movq    $0, (%rcx,%rax,8)

.Lclear_done:
    # Accumulate the histogram with scalar read-modify-write updates.
    xorl    %eax, %eax
.Lhistogram_loop:
    movq    (%rsi,%rax,8), %r9
    addq    $1, (%rcx,%r9,8)
    incq    %rax
    cmpq    %rdi, %rax
    jne     .Lhistogram_loop

    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
