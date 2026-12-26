    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64 ABI:
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist
histogram:
    # Save the arguments we need across the zeroing phase.
    movq    %rdi, %r8           # r8 = n
    movq    %rsi, %r9           # r9 = data
    movq    %rcx, %r10          # r10 = hist

    # ---- Phase 1: zero hist[0 .. nbins-1] using rep stosq ----
    movq    %rcx, %rdi          # rdi = dest = hist
    movq    %rdx, %rcx          # rcx = count = nbins
    xorl    %eax, %eax          # rax = 0 (value to store)
    rep stosq                   # zero nbins quadwords at hist

    # ---- Phase 2: count occurrences ----
    xorl    %eax, %eax          # rax = i = 0
    testq   %r8, %r8
    jz      .Ldone              # n == 0 -> nothing to count (defensive;
                                # spec guarantees n >= 1)

.Lloop:
    movq    (%r9,%rax,8), %rdx  # rdx = data[i], guaranteed in [0, nbins-1]
    incq    (%r10,%rdx,8)       # hist[data[i]]++
    incq    %rax                # i++
    cmpq    %r8, %rax
    jb      .Lloop              # while (i < n)

.Ldone:
    ret

    .size histogram, .-histogram
