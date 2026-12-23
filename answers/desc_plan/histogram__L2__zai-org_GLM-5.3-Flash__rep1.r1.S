# void histogram(long n, const long *data, long nbins, long *hist)
# System V x86-64: rdi = n, rsi = data, rdx = nbins, rcx = hist
# Zeroes hist[0..nbins-1], then hist[data[i]]++ for i in 0..n-1.
# GNU assembler, AT&T syntax.

    .text
    .globl histogram
    .p2align 4
histogram:
    # ---- Zero-fill phase ----
    # full = nbins >> 2  (number of 32-byte chunks = 4 bins each)
    # tail = nbins & 3   (0..3 remaining bins)
    movq    %rdx, %rax          # rax = nbins
    movq    %rax, %r8
    andq    $3, %r8             # r8 = tail
    shrq    $2, %rax            # rax = full

    vpxor   %ymm0, %ymm0, %ymm0 # zero 256-bit vector
    movq    %rcx, %r10          # r10 = hist cursor
    testq   %rax, %rax
    jz      .Ltail_fill

.Lfill_loop:
    vmovdqu %ymm0, (%r10)       # zero 4 bins at once
    addq    $32, %r10
    decq    %rax
    jnz     .Lfill_loop

.Ltail_fill:
    # Tail decomposition, never writing past hist + 8*nbins:
    #   tail bit 1 -> one 16-byte store (2 bins)
    #   tail bit 0 -> one 8-byte store  (1 bin)
    testb   $2, %r8b
    jz      .Lno16
    vmovdqu %xmm0, (%r10)       # 16-byte zero store (2 bins)
    addq    $16, %r10
.Lno16:
    testb   $1, %r8b
    jz      .Lno8
    xorl    %r9d, %r9d
    movq    %r9, (%r10)         # 8-byte zero store (last bin)
.Lno8:

    # ---- Counting phase (scalar, exactly n iterations) ----
.Lcount_loop:
    movq    (%rsi), %rdx        # rdx = data[i]  (guaranteed 0 <= rdx < nbins)
    incq    (%rcx,%rdx,8)       # hist[data[i]] += 1 (64-bit)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lcount_loop

.Ldone:
    vzeroupper
    ret
