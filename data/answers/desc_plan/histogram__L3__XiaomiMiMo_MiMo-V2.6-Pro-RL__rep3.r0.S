# void histogram(long n, const long *data, long nbins, long *hist);
# System V AMD64:  rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Phase 1: zero all nbins words of hist  (AVX 32-byte stores + scalar tail)
# Phase 2: scalar histogram accumulation  (no AVX2 scatter exists)

        .text
        .globl  histogram
        .type   histogram, @function
histogram:
        # ---- register setup --------------------------------------
        movq    %rcx, %r8             # r8 = hist base (kept for phase 2)
        movq    %rdx, %r9
        shrq    $2, %r9               # r9 = nbins >> 2  (4-word blocks)
        movq    %rdx, %r10
        andq    $3, %r10              # r10 = nbins & 3  (tail words)

        vpxor   %ymm0, %ymm0, %ymm0   # all-zero vector
        movq    %r8, %r11             # r11 = running store pointer

        # ---- phase 1a: zero 4 words (32 bytes) per iteration -------
        testq   %r9, %r9
        jz      .Lzero_tail
        .p2align 4
.Lzero_block:
        vmovdqu %ymm0, (%r11)         # hist[4i .. 4i+3] = 0
        addq    $32, %r11
        decq    %r9
        jnz     .Lzero_block

        # ---- phase 1b: zero 1 word (8 bytes) per iteration ---------
.Lzero_tail:
        testq   %r10, %r10
        jz      .Lzero_done
        .p2align 4
.Lzero_word:
        movq    $0, (%r11)
        addq    $8, %r11
        decq    %r10
        jnz     .Lzero_word
.Lzero_done:

        # ---- phase 2 setup ---------------------------------------
        # data elements are all in [0, nbins-1], so hist[v] is a safe
        # read-modify-write at (%r8, %rax, 8).
        movq    %rdi, %r10
        andq    $3, %r10              # r10 = n & 3  (tail elements)
        shrq    $2, %rdi              # rdi = n >> 2 (4-element blocks)

        # ---- phase 2a: 4 elements per iteration -------------------
        testq   %rdi, %rdi
        jz      .Lcount_tail
        .p2align 4
.Lcount_block:
        movq    (%rsi), %rax
        incq    (%r8, %rax, 8)        # hist[data[i]]++
        movq    8(%rsi), %rax
        incq    (%r8, %rax, 8)
        movq    16(%rsi), %rax
        incq    (%r8, %rax, 8)
        movq    24(%rsi), %rax
        incq    (%r8, %rax, 8)
        addq    $32, %rsi
        decq    %rdi
        jnz     .Lcount_block

        # ---- phase 2b: remaining 0..3 elements --------------------
.Lcount_tail:
        testq   %r10, %r10
        jz      .Ldone
        .p2align 4
.Lcount_one:
        movq    (%rsi), %rax
        incq    (%r8, %rax, 8)
        addq    $8, %rsi
        decq    %r10
        jnz     .Lcount_one

.Ldone:
        vzeroupper
        ret
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
