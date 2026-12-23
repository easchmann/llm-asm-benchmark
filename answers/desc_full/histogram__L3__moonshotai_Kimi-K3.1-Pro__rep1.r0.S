.text
.globl histogram
.type histogram, @function

histogram:
    # Save n and hist before using their argument registers for rep stosq.
    movq    %rdi, %r8               # r8  = n
    movq    %rcx, %r10              # r10 = hist base

    # Zero hist[0 .. nbins-1].
    movq    %rcx, %rdi              # destination = hist
    movq    %rdx, %rcx              # count = nbins
    xorl    %eax, %eax              # each stored quadword is zero
    cld
    rep stosq

    # rsi still points to data; rdi is reused as the data end pointer.
    leaq    (%rsi,%r8,8), %rdi

    # n >= 1, so the counting loop is entered at least once.
.Lcount_loop:
    movq    (%rsi), %rax            # bin = data[i]
    incq    (%r10,%rax,8)           # ++hist[bin]
    addq    $8, %rsi
    cmpq    %rdi, %rsi
    jne     .Lcount_loop

    ret

.size histogram, .-histogram
.section .note.GNU-stack,"",@progbits
