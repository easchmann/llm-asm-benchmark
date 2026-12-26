    .text
    .globl  histogram
    .type   histogram, @function
    .align  16
histogram:
    # System V arguments:
    #   rdi = n      (number of data elements)
    #   rsi = data   (const long *)
    #   rdx = nbins  (number of bins)
    #   rcx = hist   (long *, output only, contents undefined)
    #
    # Only caller-saved registers are used, so nothing needs to be saved.
    # The argument registers themselves may be clobbered freely.

    # ---------------- 1) clear hist[0 .. nbins-1] ----------------
    #   rax = remaining number of bins to zero, r8 = write pointer.
    #   The bulk of the clearing is done with AVX2 32-byte stores
    #   (4 longs each); a scalar tail handles the last 0..3 bins.

    vpxor   %ymm0, %ymm0, %ymm0          # four zeroed 64-bit values
    movq    %rdx, %rax                   # rax = nbins
    movq    %rcx, %r8                    # r8  = &hist[0]

.Lzero8:
    cmpq    $8, %rax
    jb      .Lzero4
    vmovdqu %ymm0, (%r8)                 # clear 4 bins
    vmovdqu %ymm0, 32(%r8)               # clear 4 more bins
    addq    $64, %r8
    subq    $8, %rax
    jmp     .Lzero8

.Lzero4:
    cmpq    $4, %rax
    jb      .Lzero_tail
    vmovdqu %ymm0, (%r8)                 # clear 4 bins
    addq    $32, %r8
    subq    $4, %rax

.Lzero_tail:                             # 0..3 bins left
    testq   %rax, %rax
    jz      .Lzero_done
.Lzero1:
    movq    $0, (%r8)                    # 8-byte store of zero
    addq    $8, %r8
    decq    %rax
    jnz     .Lzero1
.Lzero_done:

    # ---------------- 2) count data[i] ----------------
    #   rdi = remaining elements, rsi = read pointer, rcx = hist base.
    #   Every data value is guaranteed to be in [0, nbins-1], so no
    #   bounds check is needed: hist + 8*value is always inside hist.
    #   The loop is unrolled 8x; the tail handles 1..7 leftovers.

.Lcount8:
    cmpq    $8, %rdi
    jb      .Lcount_tail

    movq    0(%rsi), %rax
    addq    $1, (%rcx,%rax,8)
    movq    8(%rsi), %rax
    addq    $1, (%rcx,%rax,8)
    movq    16(%rsi), %rax
    addq    $1, (%rcx,%rax,8)
    movq    24(%rsi), %rax
    addq    $1, (%rcx,%rax,8)
    movq    32(%rsi), %rax
    addq    $1, (%rcx,%rax,8)
    movq    40(%rsi), %rax
    addq    $1, (%rcx,%rax,8)
    movq    48(%rsi), %rax
    addq    $1, (%rcx,%rax,8)
    movq    56(%rsi), %rax
    addq    $1, (%rcx,%rax,8)

    addq    $64, %rsi
    subq    $8, %rdi
    jmp     .Lcount8

.Lcount_tail:
    testq   %rdi, %rdi
    jz      .Ldone
.Lcount1:
    movq    (%rsi), %rax
    addq    $1, (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lcount1

.Ldone:
    vzeroupper                           # avoid AVX/SSE transition penalty for caller
    ret

    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
