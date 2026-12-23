    .text
    .globl  histogram
    .type   histogram, @function
# void histogram(long n /* rdi */, const long *data /* rsi */,
#                long nbins /* rdx */, long *hist /* rcx */)
histogram:
    # ---- Phase 1: zero hist[0 .. nbins-1] ----
    vpxor   %xmm0, %xmm0, %xmm0   # ymm0 = 0 (AVX encoding clears upper bits)
    leaq    (%rcx,%rdx,8), %r8    # r8 = histEnd = hist + 8*nbins
    movq    %rcx, %r9             # r9 = store cursor
    leaq    -32(%r8), %r10        # r10 = bulkLimit = histEnd - 32
.Lzero_bulk:
    cmpq    %r10, %r9             # while (cursor <= bulkLimit)
    ja      .Lzero_tail           # skipped entirely when nbins < 4
    vmovdqu %ymm0, (%r9)          # unaligned 32-byte zero store
    addq    $32, %r9
    jmp     .Lzero_bulk
.Lzero_tail:
    cmpq    %r8, %r9              # while (cursor < histEnd): nbins % 4 iters
    jae     .Lzero_done
    movq    $0, (%r9)
    addq    $8, %r9
    jmp     .Lzero_tail
.Lzero_done:
    vzeroupper                    # scalar code follows; leave clean state
    # ---- Phase 2: accumulate, exactly n iterations (n >= 1) ----
    leaq    (%rsi,%rdi,8), %r8    # r8 = dataEnd = data + 8*n
    movq    %rsi, %r9             # r9 = data cursor
.Lacc:
    movq    (%r9), %r10           # r10 = data[i]
    addq    $8, %r9
    addq    $1, (%rcx,%r10,8)     # hist[data[i]] += 1
    cmpq    %r8, %r9
    jb      .Lacc
    ret
    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
