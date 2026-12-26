# histogram.S
#
# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 calling convention:
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist
#
# Strategy:
#   Phase 1: zero hist[0..nbins-1] using 32-byte AVX stores plus scalar tail.
#   Phase 2: for each data[i], do hist[data[i]] += 1.  AVX2 has no scatter
#            store (that is AVX-512), and duplicate indices would need
#            conflict resolution, so counting is scalar, unrolled by 4
#            with a scalar tail.
#
# Register use:
#   rcx  = hist base (live throughout, used by the scaled-index increment)
#   ymm0 = zero vector (zero phase)
#   r8   = walking pointer (hist during zeroing, data during counting)
#   r9   = end pointer (hist_end, then data_end)
#   r10  = end - 32 (limit for the 32-byte-block loops)
#   rax  = scratch: current data value, used as scaled index into hist
#
# No callee-saved registers are touched (rbx, rbp, r12-r15 unused), so there
# is no prologue/epilogue and no stack frame.  The function makes no calls.

    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    # ---------------- Phase 1: zero hist[0..nbins-1] ----------------
    vpxor   %xmm0, %xmm0, %xmm0       # ymm0 = 0 (VEX form zeroes full ymm)
    leaq    (%rcx, %rdx, 8), %r9      # r9  = hist_end = hist + nbins
    leaq    -32(%r9), %r10            # r10 = hist_end - 32 (vector limit)
    movq    %rcx, %r8                 # r8  = walking pointer into hist

    # Vector loop: while r8 <= r10 (>= 32 bytes left), store 4 zero qwords.
    # Pre-tested, so nbins < 4 skips it (r10 is compared, never dereferenced).
    jmp     .Lzero_vec_check
.Lzero_vec_loop:
    vmovdqu %ymm0, (%r8)              # unaligned-capable 32-byte store
    addq    $32, %r8
.Lzero_vec_check:
    cmpq    %r10, %r8
    jbe     .Lzero_vec_loop

    # Scalar tail: zero the remaining 0..3 qwords.
    jmp     .Lzero_tail_check
.Lzero_tail_loop:
    movq    $0, (%r8)
    addq    $8, %r8
.Lzero_tail_check:
    cmpq    %r9, %r8
    jb      .Lzero_tail_loop

    # ---------------- Phase 2: count occurrences ----------------
    leaq    (%rsi, %rdi, 8), %r9      # r9  = data_end = data + n
    leaq    -32(%r9), %r10            # r10 = data_end - 32 (unroll limit)
    movq    %rsi, %r8                 # r8  = walking pointer into data

    # Main loop, unrolled by 4: while r8 <= r10 (>= 4 elements left).
    # hist[value]++ is a single memory-form RMW; value is guaranteed
    # to be in [0, nbins-1], so no masking or bounds check is needed.
    jmp     .Lcount_blk_check
.Lcount_blk_loop:
    movq    0(%r8), %rax
    incq    (%rcx, %rax, 8)           # hist[data[i+0]]++
    movq    8(%r8), %rax
    incq    (%rcx, %rax, 8)           # hist[data[i+1]]++
    movq    16(%r8), %rax
    incq    (%rcx, %rax, 8)           # hist[data[i+2]]++
    movq    24(%r8), %rax
    incq    (%rcx, %rax, 8)           # hist[data[i+3]]++
    addq    $32, %r8                  # advance by 4 longs
.Lcount_blk_check:
    cmpq    %r10, %r8
    jbe     .Lcount_blk_loop

    # Scalar tail: count the remaining 0..3 elements.
    jmp     .Lcount_tail_check
.Lcount_tail_loop:
    movq    (%r8), %rax
    incq    (%rcx, %rax, 8)
    addq    $8, %r8
.Lcount_tail_check:
    cmpq    %r9, %r8
    jb      .Lcount_tail_loop

    vzeroupper                        # avoid AVX/SSE transition penalties
    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
