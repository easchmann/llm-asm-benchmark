    .text
    .globl  histogram
    .type   histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    # ---- Pass A setup: zero vector, split nbins into /4 and %4 counts ----
    vpxor   %xmm0, %xmm0, %xmm0     # ymm0 = 0 (VEX zero-extends to 256 bits)
    movq    %rdx, %r8
    shrq    $2, %r8                 # r8 = nbins / 4  (full 32-byte blocks)
    movq    %rdx, %r9
    andq    $3, %r9                 # r9 = nbins % 4  (leftover qwords)
    movq    %rcx, %r10              # r10 = cursor over hist

    # ---- Pass A1: vector zeroing, 4 longs per store ----
    testq   %r8, %r8
    jz      .Ltail_zero
.Lzero_vec:
    vmovdqu %ymm0, (%r10)
    addq    $32, %r10
    decq    %r8
    jnz     .Lzero_vec

    # ---- Pass A2: scalar tail, 0..3 leftover bins ----
.Ltail_zero:
    testq   %r9, %r9
    jz      .Lzero_done
.Lzero_scalar:
    movq    $0, (%r10)
    addq    $8, %r10
    decq    %r9
    jnz     .Lzero_scalar

    # ---- Pass B: counting, do-while (n >= 1 by contract) ----
.Lzero_done:
    leaq    (%rsi,%rdi,8), %r11     # r11 = end pointer = data + n
    movq    %rsi, %r10              # r10 = cursor over data
.Lcount:
    movq    (%r10), %rax            # rax = data[i]
    addq    $1, (%rcx,%rax,8)       # hist[data[i]] += 1
    addq    $8, %r10
    cmpq    %r11, %r10
    jb      .Lcount

    vzeroupper                      # clear dirty YMM upper state
    ret

    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
