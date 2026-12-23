# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 ABI:
#   %rdi = n      (number of elements in data)
#   %rsi = data   (pointer to n longs, values in [0, nbins-1])
#   %rdx = nbins  (number of bins)
#   %rcx = hist   (pointer to nbins longs, output only)
#
# Computes:
#   for (b = 0; b < nbins; b++) hist[b] = 0;
#   for (i = 0; i < n; i++)     hist[data[i]]++;

    .text

    .globl histogram
    .type  histogram, @function

histogram:
    # Preserve arguments; %rdi and %rcx get clobbered by rep stosq.
    movq    %rdi, %r11              # %r11 = n
    movq    %rdx, %r8               # %r8 = nbins
    movq    %rcx, %r9               # %r9 = hist

    # ---- Zero the histogram: nbins quadwords of hist[] ----
    movq    %r9,  %rdi              # destination = hist
    xorl    %eax, %eax              # value to store = 0
    movq    %r8,  %rcx              # count = nbins quadwords
    rep
    stosq                           # hist[0..nbins-1] = 0
                                    # (%rdi, %rcx, %rax clobbered)

    # ---- Count occurrences ----
    xorl    %r10d, %r10d            # i = 0

.Lcount_loop:
    cmpq    %r11, %r10              # i vs n
    jae     .Ldone                  # i >= n -> finished

    movq    (%rsi,%r10,8), %rax     # %rax = data[i], guaranteed in [0, nbins-1]
    incq    (%r9,%rax,8)            # hist[data[i]] += 1
    incq    %r10                    # i++
    jmp     .Lcount_loop

.Ldone:
    ret

    .size histogram, .-histogram
