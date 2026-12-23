# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: %rdi = n, %rsi = data, %rdx = nbins, %rcx = hist
#
# hist[b] = count of elements in data equal to b, for 0 <= b < nbins.
# hist is cleared first (contents on entry are undefined).

    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Keep the key arguments in stable registers:
    #   %r11 = nbins        %r9 = remaining count (n)
    #   %r8  = data pointer %rcx = hist base
    movq    %rdx, %r11              # nbins
    movq    %rdi, %r9               # n
    movq    %rsi, %r8               # data

    # ---- Zero hist[0 .. nbins-1] --------------------------------------
    vpxor   %xmm0, %xmm0, %xmm0     # ymm0 = 0 (4 longs)
    movq    %rcx, %r10              # write cursor into hist

    movq    %r11, %rax
    shrq    $2, %rax                # number of 4-long (32-byte) blocks
.Lzero_vec:
    testq   %rax, %rax
    jz      .Lzero_tail
    vmovdqu %ymm0, (%r10)           # unaligned-safe 4-long zero store
    addq    $32, %r10
    decq    %rax
    jnz     .Lzero_vec

.Lzero_tail:
    movq    %r11, %rax
    andq    $3, %rax                # nbins % 4 remaining elements
.Lzero_rest:
    testq   %rax, %rax
    jz      .Lzero_done
    movq    $0, (%r10)
    addq    $8, %r10
    decq    %rax
    jnz     .Lzero_rest
.Lzero_done:

    # ---- Counting loop -------------------------------------------------
.Linc_loop:
    testq   %r9, %r9
    jz      .Ldone
    movq    (%r8), %rax             # v = data[i]  (guaranteed 0 <= v < nbins)
    addq    $8, %r8
    incq    (%rcx,%rax,8)           # hist[v]++
    decq    %r9
    jnz     .Linc_loop
.Ldone:
    vzeroupper                      # clear upper YMM state before returning
    ret

    .size histogram, .-histogram
