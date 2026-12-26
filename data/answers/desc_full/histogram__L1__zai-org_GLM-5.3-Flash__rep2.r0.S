# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 arguments:
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist
#
# Zeroes hist[0..nbins-1], then increments hist[data[i]] for each element.

    .text
    .globl  histogram
    .p2align 4
histogram:
    # Save arguments in callee-saved-free scratch registers
    # before clobbering rdi/rcx for the rep stosq zeroing.
    movq    %rcx, %r11          # r11 = hist (base pointer for output array)
    movq    %rdx, %r9           # r9 = nbins
    movq    %rdi, %r8           # r8 = n

    # ---- Zero the histogram: nbins quadwords at hist ----
    movq    %rcx, %rdi          # rdi = hist (rep stosq destination)
    movq    %rdx, %rcx          # rcx = nbins (element count)
    xorl    %eax, %eax          # value to store = 0
    rep stosq                   # hist[0..nbins-1] = 0; rcx becomes 0

    # ---- Counting loop ----
    movq    %rsi, %r10          # r10 = data pointer (keeps rsi free to reload)
.Lcount_loop:
    movq    (%r10), %rax        # rax = data[i]  (guaranteed 0 .. nbins-1)
    incq    (%r11,%rax,8)       # hist[data[i]] += 1
    addq    $8, %r10            # advance data pointer
    decq    %r8                 # --n
    jne     .Lcount_loop

    ret
    .p2align 4
