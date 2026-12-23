# void histogram(long n, const long *data, long nbins, long *hist)
# Counts occurrences of each value in data and stores them in hist.
#
# System V AMD64 arguments:
#   rdi = n        (>= 1)
#   rsi = data     (n elements, values in [0, nbins-1])
#   rdx = nbins    (>= 1)
#   rcx = hist     (nbins elements, output only)

    .text
    .globl histogram
    .type  histogram, @function

histogram:
    movq    %rdi, %r9           # r9 = n (saved across zeroing)
    movq    %rcx, %r11          # r11 = hist base pointer
    movq    %rdx, %r10          # r10 = remaining nbins to zero

    # ---- Zero hist[0 .. nbins-1] ----
    vpxor   %xmm0, %xmm0, %xmm0
    movq    %rcx, %rdi          # rdi = hist for stores

.zero_vec:                      # zero 4 longs (32 bytes) at a time
    cmpq    $4, %r10
    jb      .zero_scalar
    vmovdqu %ymm0, (%rdi)
    addq    $32, %rdi
    subq    $4, %r10
    jmp     .zero_vec

.zero_scalar:                   # zero remaining 0..3 longs
    testq   %r10, %r10          # explicitly test the tail count:
    jz      .zero_done          # (xorl-clears-flags trick was wrong; it jumped
    xorl    %eax, %eax          #  away even when a tail existed, leaving the
    movq    %r10, %rcx          #  last (nbins % 4) bins with garbage)
    rep stosq                   # stores rax (0) to (%rdi), rcx times

.zero_done:
    # ---- Count loop ----
    movq    %r9, %rcx           # rcx = n elements to process
    jmp     .count_check

.count_loop:
    movq    (%rsi), %rax        # rax = data[i] (value in [0, nbins-1])
    incq    (%r11,%rax,8)       # hist[value]++
    addq    $8, %rsi
.count_check:
    decq    %rcx
    jns     .count_loop

    vzeroupper
    ret

    .size histogram, .-histogram

    # Clobbers: rax, rcx, rdx, rdi, rsi, r8-r11 (all caller-saved or scratch).
    # No calls, no reads of initial hist contents, no overlap assumptions
    # beyond the calling convention as specified.
