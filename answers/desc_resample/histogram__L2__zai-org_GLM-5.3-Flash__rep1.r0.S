# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64 ABI:
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist
#
# For each element d in data (0 <= d < nbins), increments hist[d].
# Since hist is output-only, it must first be zeroed.

    .text
    .globl  histogram
    .type   histogram, @function

histogram:
    # Preserve arguments before using scratch registers.
    movq    %rdi, %r10              # r10 = n (remaining element count)
    movq    %rsi, %r11              # r11 = data pointer ( walking )
    movq    %rdx, %r8               # r8  = nbins
    movq    %rcx, %r9               # r9  = hist base pointer

    # Zero the output histogram: nbins * 8 bytes.
    xorl    %eax, %eax              # value to store (0)
    movq    %rcx, %rdi              # stos destination = hist
    movq    %rdx, %rcx              # stos count = nbins (qwords)
    rep stosq                       # zero hist[0 .. nbins-1]

    # Main counting loop.
.Lcount_loop:
    movq    (%r11), %rax            # rax = data[i], guaranteed in [0, nbins-1]
    incq    (%r9,%rax,8)            # hist[data[i]]++
    addq    $8, %r11                # advance data pointer
    decq    %r10                    # one fewer element to process
    jne     .Lcount_loop

    ret

    .size   histogram, .-histogram
