# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 calling convention:
#   rdi = n        (>= 1)
#   rsi = data     (n 64-bit elements, each in [0, nbins-1])
#   rdx = nbins    (>= 1)
#   rcx = hist     (nbins 64-bit elements, output only)
#
# Phase 1: zero hist with one 256-bit AVX store per four bins, then a
#          scalar tail of up to three bins.
# Phase 2: scalar counting, unrolled four elements per iteration, then a
#          scalar tail of up to three elements.
#
# Only caller-saved registers (rax, rcx, rdx, rsi, rdi, r8-r11) are used,
# so nothing needs to be saved or restored.

    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    # ------------------------------------------------------------------
    # Phase 1: hist[0 .. nbins-1] = 0
    # ------------------------------------------------------------------
    vpxor   %xmm0, %xmm0, %xmm0     # ymm0 = 0 (VEX form clears upper bits)
    movq    %rdx, %r9
    andq    $-4, %r9                # r9 = nbins & ~3 (full 4-bin blocks)
    xorl    %r8d, %r8d              # r8 = index = 0

    .p2align 4
.Lhist_vec_loop:
    cmpq    %r9, %r8
    jge     .Lhist_vec_done
    vmovdqu %ymm0, (%rcx,%r8,8)     # clear hist[r8..r8+3]; no overrun since
    addq    $4, %r8                 # r8+3 <= (nbins & ~3) - 1 < nbins
    jmp     .Lhist_vec_loop
.Lhist_vec_done:

    # Scalar tail: clears the remaining nbins mod 4 bins (0..3 stores).
.Lhist_zero_tail:
    cmpq    %rdx, %r8
    jge     .Lhist_zero_done
    movq    $0, (%rcx,%r8,8)
    addq    $1, %r8
    jmp     .Lhist_zero_tail
.Lhist_zero_done:

    vzeroupper                      # avoid AVX/SSE transition penalties

    # ------------------------------------------------------------------
    # Phase 2: for each i, hist[data[i]]++
    # ------------------------------------------------------------------
    movq    %rdi, %r9
    andq    $-4, %r9                # r9 = n & ~3 (full 4-element blocks)
    xorl    %r8d, %r8d              # r8 = index = 0
    # rdx (nbins) is dead now; reuse it as a bin temporary.

    .p2align 4
.Lcount_unrolled:
    cmpq    %r9, %r8
    jge     .Lcount_unrolled_done
    movq    (%rsi,%r8,8),   %rax    # bins of data[r8 .. r8+3]
    movq    8(%rsi,%r8,8),  %rdx
    movq    16(%rsi,%r8,8), %r10
    movq    24(%rsi,%r8,8), %r11
    # All four loads happen before any update; safe because data and
    # hist do not overlap.  Equal bins still get one RMW increment each.
    incq    (%rcx,%rax,8)
    incq    (%rcx,%rdx,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)
    addq    $4, %r8
    jmp     .Lcount_unrolled
.Lcount_unrolled_done:

    # Scalar tail: handles the remaining n mod 4 elements (0..3).
.Lcount_tail:
    cmpq    %rdi, %r8
    jge     .Lcount_tail_done
    movq    (%rsi,%r8,8), %rax
    incq    (%rcx,%rax,8)
    addq    $1, %r8
    jmp     .Lcount_tail
.Lcount_tail_done:

    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
