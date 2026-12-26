# void histogram(long n, const long *data, long nbins, long *hist)
# System V x86-64: n = rdi, data = rsi, nbins = rdx, hist = rcx
    .text
    .globl histogram
histogram:
    # Zero hist: for (b = 0; b < nbins; b++) hist[b] = 0;
    xorl    %eax, %eax          # b = 0
.Lzero:
    movq    $0, (%rcx,%rax,8)   # hist[b] = 0
    incq    %rax
    cmpq    %rdx, %rax          # b < nbins ?
    jl      .Lzero

    # Count: for (i = 0; i < n; i++) hist[data[i]]++;
    xorl    %eax, %eax          # i = 0
.Lcount:
    movq    (%rsi,%rax,8), %r8  # r8 = data[i]
    incq    (%rcx,%r8,8)        # hist[data[i]]++
    incq    %rax
    cmpq    %rdi, %rax          # i < n ?
    jl      .Lcount

    retl
