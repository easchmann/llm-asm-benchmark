        .text
        .globl  histogram
        .type   histogram, @function

# -----------------------------------------------------------------------------
# void histogram(long n, const long *data, long nbins, long *hist);
#
#   %rdi = n      number of data elements      (n     >= 1)
#   %rsi = data   const long *data             (values in [0, nbins-1])
#   %rdx = nbins  number of histogram bins     (nbins >= 1)
#   %rcx = hist   long *hist                   (output, nbins longs)
#
# Only caller-saved registers are used, so no stack frame / prologue is needed.
# -----------------------------------------------------------------------------
histogram:
        # =====================================================================
        # Phase 1:  hist[b] = 0   for 0 <= b < nbins
        # =====================================================================
        xorl    %r10d, %r10d            # r10 = 0  (zero value for scalar stores)
        movq    %rcx, %r8               # r8  = running pointer into hist
        movq    %rdx, %r11              # r11 = number of longs still to clear

        # --- scalar prefix until hist is 32-byte aligned --------------------
        movq    %r8, %rax
        andq    $31, %rax               # byte offset inside a 32-byte block
        jz      .Lzmain
        negq    %rax
        addq    $32, %rax
        shrq    $3, %rax                # longs to store before the boundary
        cmpq    %r11, %rax
        jae     .Lztail                 # whole buffer fits in the unaligned head
        subq    %rax, %r11
.Lzhead:
        movq    %r10, (%r8)
        addq    $8, %r8
        decq    %rax
        jnz     .Lzhead

        # --- AVX2 loop: 64 bytes (8 longs) per iteration, stores are aligned -
.Lzmain:
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %r11, %rax
        shrq    $3, %rax                # number of 8-long blocks
        jz      .Lztail
.Lzloop:
        vmovdqa %ymm0, (%r8)
        vmovdqa %ymm0, 32(%r8)
        addq    $64, %r8
        decq    %rax
        jnz     .Lzloop
        andq    $7, %r11                # remaining 0..7 longs

        # --- scalar tail ----------------------------------------------------
.Lztail:
        testq   %r11, %r11
        jz      .Lzdone
.Lzscalar:
        movq    %r10, (%r8)
        addq    $8, %r8
        decq    %r11
        jnz     .Lzscalar

.Lzdone:
        # =====================================================================
        # Phase 2:  hist[data[i]]++   for 0 <= i < n
        # =====================================================================
        testq   %rdi, %rdi
        jle     .Ldone                  # n >= 1 by contract, stay defensive
        cmpq    $8, %rdi
        jb      .Lctail

        # 8 elements per iteration; loads are grouped so that several
        # read-modify-writes are in flight simultaneously (memory-level
        # parallelism), which is what dominates this kernel.
.Lcloop:
        movq     0(%rsi), %rax
        movq     8(%rsi), %r8
        movq    16(%rsi), %r9
        movq    24(%rsi), %r10
        incq    (%rcx,%rax,8)
        incq    (%rcx,%r8,8)
        incq    (%rcx,%r9,8)
        incq    (%rcx,%r10,8)

        movq    32(%rsi), %rax
        movq    40(%rsi), %r8
        movq    48(%rsi), %r9
        movq    56(%rsi), %r10
        incq    (%rcx,%rax,8)
        incq    (%rcx,%r8,8)
        incq    (%rcx,%r9,8)
        incq    (%rcx,%r10,8)

        addq    $64, %rsi
        subq    $8, %rdi
        cmpq    $8, %rdi
        jae     .Lcloop

        # --- scalar tail for the remaining 0..7 elements --------------------
.Lctail:
        testq   %rdi, %rdi
        jz      .Ldone
.Lcts:
        movq    (%rsi), %rax
        addq    $8, %rsi
        incq    (%rcx,%rax,8)
        decq    %rdi
        jnz     .Lcts

.Ldone:
        ret

        .size   histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
