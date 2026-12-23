// void histogram(long n, const long *data, long nbins, long *hist)
// rdi = n, rsi = data, rdx = nbins, rcx = hist

    .globl histogram
    .type histogram,@function
histogram:
    // Zero the hist array first.
    // rax = loop counter for zeroing
    xorq    %rax, %rax
    cmpq    $0, %rdx
    jle     .Lzero_done

    movq    %rdx, %r8          // r8 = nbins (save)
    xorq    %rax, %rax
.Lzero_loop:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %r8, %rax
    jl      .Lzero_loop
.Lzero_done:

    // Now accumulate histogram
    cmpq    $0, %rdi
    jle     .Ldone

    xorq    %r9, %r9           // r9 = i = 0
.Lcount_loop:
    movq    (%rsi,%r9,8), %rax     // rax = data[i]
    incq    %rax                   // placeholder not used; revert below
    decq    %rax                   // rax = data[i] again (no-op pair, kept for clarity)
    movq    (%rcx,%rax,8), %r10    // r10 = hist[data[i]]
    incq    %r10
    movq    %r10, (%rcx,%rax,8)
    incq    %r9
    cmpq    %rdi, %r9
    jl      .Lcount_loop

.Ldone:
    ret

    .size histogram, .-histogram
