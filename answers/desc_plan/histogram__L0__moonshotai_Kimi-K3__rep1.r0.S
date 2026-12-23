# ---------------------------------------------------------------------------
# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 argument registers:
#   rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Implementation:
#   Phase 1: hist[0..nbins-1] = 0         (AVX2, 32-byte stores + scalar tail)
#   Phase 2: for each i: hist[data[i]]++  (scalar RMW, unrolled 4x + tail)
#
# Uses only caller-saved registers (rax, rcx, rdx, rsi, rdi, r9, r10, r11,
# ymm0); no stack frame, no calls, nothing to save/restore.
# ---------------------------------------------------------------------------
    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    # ---------------- Phase 1: zero hist[0 .. nbins-1] ----------------
    vpxor   %xmm0, %xmm0, %xmm0       # ymm0 = all zeros (VEX form clears full YMM)
    leaq    (%rcx,%rdx,8), %r9        # r9  = end pointer = hist + nbins (byte addr)
    movq    %rcx, %r10                # r10 = walking store pointer

.Lzero_vec:                           # while (r10 + 32 <= end) store 4 longs
    leaq    32(%r10), %r11
    cmpq    %r9, %r11
    ja      .Lzero_tail               # fewer than 4 longs left
    vmovdqu %ymm0, (%r10)
    movq    %r11, %r10                # r10 += 32
    jmp     .Lzero_vec

.Lzero_tail:                          # while (r10 < end) store 1 long (0..3 iters)
    cmpq    %r9, %r10
    jae     .Lcount_setup
    movq    $0, (%r10)
    addq    $8, %r10
    jmp     .Lzero_tail

    # ---------------- Phase 2: hist[data[i]]++ for i in [0,n) ---------
    # rsi = walking read pointer, rdi = remaining elements (counts down),
    # rcx = hist base (unchanged). rax/r9/r10/r11 = loaded bin indices.
.Lcount_setup:
.Lcount_vec:                          # while (rdi >= 4) process 4 elements
    cmpq    $4, %rdi
    jl      .Lcount_tail
    movq      (%rsi), %rax            # load 4 indices first
    movq     8(%rsi), %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11
    incq    (%rcx,%rax,8)             # independent serializable RMW per element
    incq    (%rcx,%r9,8)              # (duplicate indices handled correctly)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)
    addq    $32, %rsi                 # rsi += 4 * sizeof(long)
    subq    $4, %rdi
    jmp     .Lcount_vec

.Lcount_tail:                         # while (rdi >= 1) process 1 element (0..3 iters)
    testq   %rdi, %rdi
    jle     .Ldone
    movq    (%rsi), %rax
    incq    (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %rdi
    jmp     .Lcount_tail

.Ldone:
    vzeroupper                        # clear dirty upper YMM state before ret
    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
