# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V x86-64 calling convention:
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist
#
# Counts occurrences of each value 0..nbins-1 in data, storing count
# for value b in hist[b]. Scalar implementation, no external calls.

    .text
    .globl histogram
    .type  histogram, @function

histogram:
    # ---- Zero the hist array (nbins longs) ----
    xorl    %r8d, %r8d                  # index i = 0
.Lzero:
    movq    $0, (%rcx,%r8,8)            # hist[i] = 0
    incq    %r8
    cmpq    %rdx, %r8                   # i < nbins ?
    jl      .Lzero

    # ---- Count occurrences ----
    xorl    %r8d, %r8d                  # index i = 0
.Lcount:
    movq    (%rsi,%r8,8), %rax          # v = data[i]  (0 <= v < nbins)
    incq    (%rcx,%rax,8)               # hist[v]++
    incq    %r8
    cmpq    %rdi, %r8                   # i < n ?
    jl      .Lcount

    ret

    .size   histogram, . - histogram
