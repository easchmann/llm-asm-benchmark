    .text
    .globl histogram
    .type histogram, @function
histogram:
    # Preserve the arguments needed after rep stosq.
    movq    %rdi, %r9               # r9  = n
    movq    %rsi, %r8               # r8  = data
    movq    %rcx, %r10              # r10 = hist base

    # Zero hist[0 .. nbins-1].
    movq    %rcx, %rdi              # destination = hist
    movq    %rdx, %rcx              # count = nbins
    xorl    %eax, %eax
    cld
    rep stosq

    testq   %r9, %r9
    je      .Ldone

    # Accumulate the histogram.
    .p2align 4
.Lloop:
    movq    (%r8), %rax             # bin = data[i]
    addq    $8, %r8
    incq    (%r10,%rax,8)           # hist[bin]++
    decq    %r9
    jnz     .Lloop

.Ldone:
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
