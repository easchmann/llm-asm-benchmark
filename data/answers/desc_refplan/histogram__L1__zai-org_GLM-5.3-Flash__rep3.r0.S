# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: n = rdi, data = rsi, nbins = rdx, hist = rcx

    .text
    .globl histogram
    .type  histogram, @function
histogram:
    # --- Loop 1: clear hist[0 .. nbins-1] ---
    xorl    %eax, %eax          # b = 0
.Lclear:
    cmpq    %rdx, %rax          # b < nbins ?
    jae     .Lclear_done
    movq    $0, (%rcx,%rax,8)   # hist[b] = 0
    incq    %rax
    jmp     .Lclear
.Lclear_done:

    # --- Loop 2: count occurrences ---
    xorl    %eax, %eax          # i = 0
.Lcount:
    cmpq    %rdi, %rax          # i < n ?
    jae     .Ldone
    movq    (%rsi,%rax,8), %r8  # r8 = data[i]
    incq    (%rcx,%r8,8)        # hist[data[i]] += 1
    incq    %rax
    jmp     .Lcount
.Ldone:
    ret
    .size histogram, .-histogram
