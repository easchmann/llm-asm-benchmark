# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
# GNU assembler, AT&T syntax. Uses AVX2 for the zeroing phase; no AVX-512.
# No callee-saved registers are touched, no stack, no calls.

    .text
    .globl histogram
    .type  histogram, @function
histogram:
    # r8 = hist base (caller-saved, so no saving needed)
    movq    %rcx, %r8

    # ---- Phase A: zero hist[0..nbins-1] -------------------------------
    # byte count = nbins * 8
    vpxor   %ymm0, %ymm0, %ymm0
    shlq    $3, %rdx

.Lzero32:
    cmpq    $32, %rdx
    jb      .Lzero_tail
    vmovdqu %ymm0, (%rcx)
    addq    $32, %rcx
    subq    $32, %rdx
    jmp     .Lzero32

.Lzero_tail:
    testq   %rdx, %rdx          # rdx is one of 0, 8, 16, 24 here
    jz      .Lzero_done
    cmpq    $16, %rdx
    jb      .Lzero8
    vmovdqu %xmm0, (%rcx)       # 16-byte remaining chunk
    addq    $16, %rcx
    subq    $16, %rdx
    jz      .Lzero_done         # exactly 16 had been left
.Lzero8:
    movq    $0, (%rcx)          # final 8 bytes
.Lzero_done:
    vzeroupper                  # clear upper ymm state before returning

    # ---- Phase B: counting loop (scalar, sequential scan of data) -----
    movq    %r8, %rcx           # rcx = hist base for indexed increments

    # 2x unrolled: load both bin indices first, then increment in original
    # order so duplicate values in data are all counted correctly.
    movq    %rdi, %r9
    shrq    $1, %r9             # number of pairs
    jz      .Lcount_tail        # n == 1: single-element tail only

.Lcount2:
    movq    (%rsi), %rax        # data[i]
    movq    8(%rsi), %rdx       # data[i+1]
    incq    (%rcx,%rax,8)       # hist[data[i]]++
    incq    (%rcx,%rdx,8)       # hist[data[i+1]]++
    addq    $16, %rsi
    decq    %r9
    jnz     .Lcount2

    testq   $1, %rdi
    jz      .Ldone              # n was even

.Lcount_tail:
    movq    (%rsi), %rax
    incq    (%rcx,%rax,8)

.Ldone:
    ret

    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
