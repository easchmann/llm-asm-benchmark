# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: n = rdi, data = rsi, nbins = rdx, hist = rcx

    .text
    .globl histogram
    .type histogram, @function
histogram:
    # ---- Loop 1: zero hist[0 .. nbins-1] ----
    xorq    %rax, %rax          # b = 0
.Lzero:
    cmpq    %rdx, %rax          # b < nbins ?
    jge     .Lzero_done
    movq    $0, (%rcx,%rax,8)   # hist[b] = 0
    incq    %rax
    jmp     .Lzero
.Lzero_done:

    # ---- Loop 2: count occurrences ----
    xorq    %rax, %rax          # i = 0
.Lcount:
    cmpq    %rdi, %rax          # i < n ?
    jge     .Ldone
    movq    (%rsi,%rax,8), %r8  # r8 = data[i]
    incq    (%rcx,%r8,8)        # hist[data[i]]++
    incq    %rax
    jmp     .Lcount
.Ldone:
    ret

    .size histogram, .-histogram
