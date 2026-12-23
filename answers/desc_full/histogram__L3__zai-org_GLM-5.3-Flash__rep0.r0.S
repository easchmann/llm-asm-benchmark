# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 ABI:
#   rdi = n        (number of elements in data)
#   rsi = data     (pointer to n longs, each in [0, nbins-1])
#   rdx = nbins    (number of bins)
#   rcx = hist     (output array of nbins longs, contents undefined on entry)

    .text
    .globl histogram
    .type  histogram, @function
histogram:
    # Save nbins in a callee-saved-free scratch register
    movq    %rdx, %r9           # r9 = nbins

    # ------------------------------------------------------------------
    # Zero the histogram: for (i = 0; i < nbins; i++) hist[i] = 0;
    # ------------------------------------------------------------------
    xorl    %r8d, %r8d          # r8 = i = 0
    testq   %r9, %r9
    jz      .Lzero_done
.Lzero_loop:
    movq    $0, (%rcx,%r8,8)    # hist[i] = 0
    incq    %r8
    cmpq    %r9, %r8
    jb      .Lzero_loop
.Lzero_done:

    # ------------------------------------------------------------------
    # Count: for (i = 0; i < n; i++) hist[data[i]]++;
    # ------------------------------------------------------------------
    xorl    %r8d, %r8d          # r8 = i = 0
    cmpq    $0, %rdi
    je      .Ldone
.Lcount_loop:
    movq    (%rsi,%r8,8), %r10  # r10 = data[i]  (guaranteed in [0, nbins-1])
    incq    (%rcx,%r10,8)       # hist[data[i]]++
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lcount_loop

.Ldone:
    ret
.Lsize_histogram:
    .size histogram, .-histogram

    # note: no other functions are called; no stack frame needed.
