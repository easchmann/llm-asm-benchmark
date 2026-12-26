# histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 ABI:
#   %rdi = n      (>= 1)     %rsi = data   (n qwords, values in [0, nbins-1])
#   %rdx = nbins  (>= 1)     %rcx = hist   (nbins qwords, output only)
#
# Phase A: zero hist[0 .. nbins-1]  (AVX2, 4 longs per store + scalar tail)
# Phase B: hist[data[i]] += 1       (scalar, 4-way unrolled + tail)
#
# No callee-saved registers are used, so there is no prologue/epilogue.

        .text
        .globl  histogram
        .type   histogram, @function
histogram:
        # -----------------------------------------------------------------
        # Phase A : clear histogram
        # -----------------------------------------------------------------
        vpxor   %ymm0, %ymm0, %ymm0        # ymm0 = all-zero fixed-width value

        movq    %rcx, %r8                  # running pointer over hist
        movq    %rdx, %r11                 # q = nbins >> 2
        shrq    $2, %r11

        testq   %r11, %r11                 # no full 32-byte blocks?
        je      .Lzero_vec_done

.Lzero_vec:
        vmovdqu %ymm0, (%r8)               # unaligned 32-byte zero store
        addq    $32, %r8
        decq    %r11
        jnz     .Lzero_vec

.Lzero_vec_done:
        movq    %rdx, %r11                 # r = nbins & 3
        andq    $3, %r11
        testq   %r11, %r11
        je      .Lzero_tail_done

.Lzero_tail:
        movq    $0, (%r8)                  # 8-byte zero store
        addq    $8, %r8
        decq    %r11
        jnz     .Lzero_tail

.Lzero_tail_done:
        # -----------------------------------------------------------------
        # Phase B : counting loop
        #   hist[data[i]] += 1, addressed as (%rcx, index, 8)
        # -----------------------------------------------------------------
        movq    %rdi, %r11                 # r11 = n >> 2  (unrolled groups)
        shrq    $2, %r11
        andq    $3, %rdi                   # rdi = n & 3   (tail elements)

        testq   %r11, %r11
        je      .Lmain_done

.Lmain:
        movq    (%rsi), %rax
        movq    8(%rsi), %r8
        movq    16(%rsi), %r9
        movq    24(%rsi), %r10

        incq    (%rcx,%rax,8)              # all indices are in [0, nbins-1]
        incq    (%rcx,%r8,8)
        incq    (%rcx,%r9,8)
        incq    (%rcx,%r10,8)

        addq    $32, %rsi
        decq    %r11
        jnz     .Lmain

.Lmain_done:
        testq   %rdi, %rdi
        je      .Ldone

.Ltail:
        movq    (%rsi), %rax
        incq    (%rcx,%rax,8)
        addq    $8, %rsi
        decq    %rdi
        jnz     .Ltail

.Ldone:
        vzeroupper
        ret

        .size   histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
