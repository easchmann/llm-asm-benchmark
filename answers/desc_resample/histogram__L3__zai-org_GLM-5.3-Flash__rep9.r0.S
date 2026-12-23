# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 ABI:
#   rdi = n        (number of elements in data)
#   rsi = data     (pointer to n longs, each value in [0, nbins-1])
#   rdx = nbins    (number of bins)
#   rcx = hist     (pointer to nbins longs, output only)
#
# Algorithm:
#   1. Zero-fill hist[0 .. nbins-1]  (contents are undefined on entry).
#   2. For each element v in data, increment hist[v].
#
# Only instructions from the SSE2/AVX-era baseline (integer ops) are used;
# no AVX-512 and no external calls.

    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    # ---- Save the arguments in callee-saved-safe scratch registers ----
    movq    %rdi, %r10              # r10 = n
    movq    %rsi, %r11              # r11 = data pointer (walking)
    movq    %rdx, %r9               # r9  = nbins

    # ---- Step 1: zero-fill the histogram ----
    # rep stosq needs: rdi = dest, rcx = count, al = fill value.
    # Move hist into rdi and nbins into rcx; hist is kept in rdi afterwards
    # so we can index the bins directly with a scaled register below.
    movq    %rcx, %rdi              # rdi = hist
    movq    %r9,  %rcx              # rcx = nbins (quadword count)
    xorl    %eax, %eax              # eax = 0 (fill value)
    rep stosq                       # hist[0..nbins-1] = 0

    # ---- Step 2: accumulate counts ----
    testq   %r10, %r10              # n >= 1 per contract, but be safe
    je      .Ldone

.Lcount_loop:
    movq    (%r11), %rax            # rax = data[i]  (value in [0, nbins-1])
    incq    (%rdi,%rax,8)           # ++hist[value]
    addq    $8, %r11                # advance data pointer
    decq    %r10                    # --n
    jne     .Lcount_loop

.Ldone:
    ret
    .size   histogram, .-histogram
