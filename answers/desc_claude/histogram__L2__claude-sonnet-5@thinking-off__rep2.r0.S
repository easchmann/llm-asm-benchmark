# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Strategy: zero hist[0..nbins-1], then for each data element increment
# hist[data[i]].

    .globl histogram
    .text
histogram:
    # Zero the histogram array first.
    xorq    %rax, %rax
    testq   %rdx, %rdx
    jle     .Lzero_done

    movq    %rdx, %r8          # r8 = nbins
    xorq    %r9, %r9           # r9 = index

    # If nbins >= 4, use SSE2 to zero 2 longs (16 bytes) at a time.
    movq    %r8, %r10
    andq    $-2, %r10          # r10 = nbins rounded down to even
    pxor    %xmm0, %xmm0
.Lzero_sse_loop:
    cmpq    %r10, %r9
    jge     .Lzero_tail
    movupd  %xmm0, (%rcx,%r9,8)
    addq    $2, %r9
    jmp     .Lzero_sse_loop

.Lzero_tail:
    cmpq    %r8, %r9
    jge     .Lzero_done
    movq    $0, (%rcx,%r9,8)
    incq    %r9
    jmp     .Lzero_tail

.Lzero_done:
    # Now count occurrences.
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r9, %r9           # r9 = i (index into data)
.Lcount_loop:
    cmpq    %rdi, %r9
    jge     .Ldone
    movq    (%rsi,%r9,8), %rax  # rax = data[i]
    incq    (%rcx,%rax,8)
    incq    %r9
    jmp     .Lcount_loop

.Ldone:
    ret
