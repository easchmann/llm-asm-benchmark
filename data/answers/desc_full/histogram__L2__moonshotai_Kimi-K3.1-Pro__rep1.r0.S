.text
.globl histogram
.type histogram, @function
histogram:
    # Arguments:
    #   rdi = n, rsi = data, rdx = nbins, rcx = hist

    movq    %rcx, %r8           # Preserve hist base address.
    movq    %rdi, %r9           # Preserve n.

    # Zero all nbins elements of hist.
    movq    %rdx, %rcx          # rep stosq count.
    movq    %r8, %rdi           # Destination.
    xorl    %eax, %eax          # 64-bit zero value in rax.
    cld
    rep stosq

    testq   %r9, %r9
    jle     .Lhistogram_done

.p2align 4
.Lhistogram_loop:
    movq    (%rsi), %rax        # Bin index; guaranteed in [0, nbins).
    incq    (%r8,%rax,8)        # ++hist[data[i]].
    addq    $8, %rsi
    decq    %r9
    jne     .Lhistogram_loop

.Lhistogram_done:
    ret
.size histogram, .-histogram

.section .note.GNU-stack,"",@progbits
