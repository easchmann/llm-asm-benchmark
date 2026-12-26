# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

    .globl histogram
    .type histogram,@function
histogram:
    # First zero out hist[0..nbins-1]
    xorq    %rax, %rax
    testq   %rdx, %rdx
    jle     .Ldone_all      # nbins <= 0 shouldn't happen but guard
.Lzero_loop:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdx, %rax
    jl      .Lzero_loop

    # Now count
    xorq    %rax, %rax          # index i = 0
    testq   %rdi, %rdi
    jle     .Ldone_all
.Lcount_loop:
    movq    (%rsi,%rax,8), %r8   # value = data[i]
    incq    (%rcx,%r8,8)         # hist[value]++
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lcount_loop

.Ldone_all:
    ret
    .size histogram, .-histogram
