# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: n = rdi, data = rsi, nbins = rdx, hist = rcx

.text
.globl histogram
.type histogram, @function
histogram:
    # ---- Loop 1: zero hist[0 .. nbins-1] ----
    xorl    %eax, %eax          # b = 0
    testq   %rdx, %rdx
    jz      .Lzero_done         # nbins == 0 (spec says >= 1, but be safe)
.Lzero:
    movq    $0, (%rcx,%rax,8)   # hist[b] = 0
    incq    %rax
    cmpq    %rdx, %rax
    jl      .Lzero
.Lzero_done:

    # ---- Loop 2: count occurrences ----
    testq   %rdi, %rdi
    jz      .Lcount_done        # n == 0 (spec says >= 1, but be safe)
    xorl    %eax, %eax          # i = 0
.Lcount:
    movq    (%rsi,%rax,8), %r8  # r8 = data[i]
    incq    (%rcx,%r8,8)        # hist[r8]++
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lcount
.Lcount_done:

    retq
.size histogram, .-histogram
