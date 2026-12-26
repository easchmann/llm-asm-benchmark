    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: n=%rdi, data=%rsi, nbins=%rdx, hist=%rcx
histogram:
    movq    %rdx, %r8            # r8 = nbins
    movq    %rcx, %r9            # r9 = running pointer into hist
    movq    %r8,  %r10           # r10 = remaining elements to zero

    vpxor   %xmm0, %xmm0, %xmm0  # ymm0 = 0

.Lzero_vec:
    cmpq    $32, %r10            # need at least 4 longs (32 bytes)
    jb      .Lzero_tail
    vmovdqu %ymm0, (%r9)         # zero 4 entries at once (unaligned-safe)
    addq    $32, %r9
    subq    $4,  %r10
    jmp     .Lzero_vec

.Lzero_tail:
    testq   %r10, %r10
    jz      .Lzero_done
    movq    $0, (%r9)
    addq    $8, %r9
    decq    %r10
    jmp     .Lzero_tail

.Lzero_done:
    vzeroupper
    movq    %rdi, %r10           # r10 = n (guaranteed >= 1)

.Lcount:
    movq    (%rsi), %rax         # rax = data[i], in [0, nbins-1]
    incq    (%rcx,%rax,8)        # hist[data[i]] += 1
    addq    $8, %rsi
    decq    %r10
    jnz     .Lcount

    ret
.Lsize_histogram:
    .size histogram, .Lsize_histogram-histogram

    .section .note.GNU-stack,"",@progbits
