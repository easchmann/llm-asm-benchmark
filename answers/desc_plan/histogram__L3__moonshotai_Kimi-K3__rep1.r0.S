# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 arguments:
#   rdi = n        rsi = data
#   rdx = nbins    rcx = hist
#
# Pass 1: zero hist[0..nbins-1] with AVX stores (scalar for tiny nbins).
# Pass 2: scalar counting loop, 4x unrolled, plus a scalar tail.
#
# No callee-saved registers are used, so there is no prologue/epilogue.

    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    # ---------------------------------------------------------------
    # Pass 1: zero hist[0 .. nbins-1]
    # ---------------------------------------------------------------
    vpxor   %xmm0, %xmm0, %xmm0       # ymm0 = 0 (VEX form zeroes upper bits)

    cmpq    $4, %rdx
    jb      .Lzero_small              # nbins in {1,2,3}: go scalar

    # nbins >= 4:
    movq    %rdx, %r9
    shrq    $2, %r9                   # q  = nbins >> 2   (full 4-long blocks)
    shlq    $5, %r9                   # L  = q << 5       (bytes in full blocks)
    xorl    %r8d, %r8d                # byte offset = 0

    .p2align 4
.Lzero_vec:
    vmovdqu %ymm0, (%rcx,%r8)         # store 32 zero bytes
    addq    $32, %r8
    cmpq    %r9, %r8
    jb      .Lzero_vec

    # rem = nbins & 3
    testl   $3, %edx
    jz      .Lzero_done
    vmovdqu %ymm0, -32(%rcx,%rdx,8)   # overlapping store covers last rem bins
    jmp     .Lzero_done               # (in-bounds because nbins >= 4)

.Lzero_small:
    xorl    %r8d, %r8d                # element index = 0
.Lzero_scalar:
    movq    $0, (%rcx,%r8,8)
    incq    %r8
    cmpq    %rdx, %r8
    jb      .Lzero_scalar

.Lzero_done:
    # ---------------------------------------------------------------
    # Pass 2: for each i, hist[data[i]] += 1
    # ---------------------------------------------------------------
    movq    %rdi, %r11
    andq    $-4, %r11                 # n4 = n rounded down to multiple of 4
    xorl    %r8d, %r8d                # i = 0
    # rdx (nbins) is dead from here on; reused as scratch

    .p2align 4
.Lcount_main:
    cmpq    %r11, %r8
    jae     .Lcount_main_done
    movq    0(%rsi,%r8,8), %rax       # v0 = data[i]
    addq    $1, (%rcx,%rax,8)         # hist[v0]++
    movq    8(%rsi,%r8,8), %rdx       # v1 = data[i+1]
    addq    $1, (%rcx,%rdx,8)         # hist[v1]++
    movq    16(%rsi,%r8,8), %r9       # v2 = data[i+2]
    addq    $1, (%rcx,%r9,8)          # hist[v2]++
    movq    24(%rsi,%r8,8), %r10      # v3 = data[i+3]
    addq    $1, (%rcx,%r10,8)         # hist[v3]++
    addq    $4, %r8
    jmp     .Lcount_main

.Lcount_main_done:
    .p2align 4
.Lcount_tail:
    cmpq    %rdi, %r8
    jae     .Lcount_done
    movq    (%rsi,%r8,8), %rax        # v = data[i]
    addq    $1, (%rcx,%rax,8)         # hist[v]++
    incq    %r8
    jmp     .Lcount_tail

.Lcount_done:
    vzeroupper                        # avoid AVX->SSE transition penalty
    ret
    .size   histogram, .-histogram
