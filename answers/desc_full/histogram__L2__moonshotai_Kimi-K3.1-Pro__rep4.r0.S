    .text
    .globl histogram
    .type histogram, @function
    .p2align 4
histogram:
    # Arguments:
    #   rdi = n, rsi = data, rdx = nbins, rcx = hist

    movq    %rdi, %r8              # preserve n
    movq    %rcx, %r10             # preserve hist base address

    # Zero all nbins elements of hist.
    movq    %r10, %rdi
    movq    %rdx, %rcx
    xorl    %eax, %eax
    rep stosq

    # Count the data values. n is guaranteed to be at least 1.
    .p2align 4
.Lcount:
    movq    (%rsi), %rax
    incq    (%r10,%rax,8)
    addq    $8, %rsi
    decq    %r8
    jne     .Lcount

    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
