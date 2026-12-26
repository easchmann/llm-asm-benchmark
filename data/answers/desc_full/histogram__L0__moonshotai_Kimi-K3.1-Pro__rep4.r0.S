    .text
    .globl histogram
    .type histogram, @function
histogram:
    # Arguments on entry:
    #   rdi = n, rsi = data, rdx = nbins, rcx = hist

    movq    %rdi, %r8           # Preserve n.
    movq    %rcx, %r9           # Preserve the histogram base address.

    # Zero hist[0..nbins-1].
    movq    %rdx, %rcx          # rep count = nbins
    movq    %r9, %rdi           # Destination = hist
    xorl    %eax, %eax          # 64-bit value to store = 0
    rep stosq

    # Count the data values.  n is at least one, but retain the test so
    # that a zero-length input would also be handled correctly.
    testq   %r8, %r8
    je      .Ldone

    .p2align 4
.Lcount_loop:
    movq    (%rsi), %rax        # Bin index; guaranteed to be in range.
    addq    $8, %rsi
    incq    (%r9,%rax,8)        # hist[data[i]]++
    decq    %r8
    jne     .Lcount_loop

.Ldone:
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
