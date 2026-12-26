# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 calling convention:
#   rdi = n          (number of elements in data, >= 1)
#   rsi = data       (pointer to n longs; each value in [0, nbins-1])
#   rdx = nbins      (number of bins, >= 1)
#   rcx = hist       (pointer to nbins longs, output only)
#
# Counts occurrences of each value b in data and stores the count
# for value b in hist[b]. hist is zero-initialized first since its
# initial contents are undefined.

    .text
    .globl  histogram
    .type   histogram, @function
    .align  16

histogram:
    # --- Zero-initialize the histogram (nbins longs) ---
    xorl    %eax, %eax          # rax = 0
    movq    %rdx, %r9           # r9 = remaining bins to zero
    movq    %rcx, %r8           # r8 = hist pointer
.Lzero:
    movq    %rax, (%r8)         # *hist++ = 0
    addq    $8, %r8
    decq    %r9
    jnz     .Lzero

    # --- Main counting loop ---
    movq    %rcx, %r8           # r8 = hist base pointer
.Lcount:
    movq    (%rsi), %rax        # rax = data[i] (value in [0, nbins-1])
    incq    (%r8, %rax, 8)      # hist[value]++
    addq    $8, %rsi            # advance data pointer
    decq    %rdi
    jnz     .Lcount

    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
