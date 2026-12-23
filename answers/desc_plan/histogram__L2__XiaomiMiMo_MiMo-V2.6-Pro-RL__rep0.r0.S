/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * x86-64, System V AMD64 ABI, GNU assembler, AT&T syntax.
 *   %rdi = n, %rsi = data, %rdx = nbins, %rcx = hist
 *
 * Requires SSE2/AVX2; uses no AVX-512 and calls no other function.
 */

        .text
        .globl  histogram
        .type   histogram, @function
histogram:
        /*
         * Fast path: nbins == 1 forces every data[i] == 0, therefore
         * hist[0] == n.  (harmless micro-optimisation, also valid for n == 1)
         */
        cmpq    $1, %rdx
        jne     .Lfill
        movq    %rdi, (%rcx)
        ret

.Lfill:
        /* ----------------------------------------------------------
         * Phase 1: zero hist[0 .. nbins-1] (hist is output only).
         * ---------------------------------------------------------- */
        vpxor   %ymm0, %ymm0, %ymm0         /* all-zero 256-bit vector */

        movq    %rcx, %r9                   /* %r9 = running write ptr   */
        movq    %rdx, %r10
        shrq    $2, %r10                    /* # of full 4-bin groups    */
        je      .Lzero_tail                 /* nbins < 4 -> no bulk      */

.Lzero_loop:
        vmovdqu %ymm0, (%r9)                /* 4 qwords = 32 bytes       */
        addq    $32, %r9
        decq    %r10
        jne     .Lzero_loop

.Lzero_tail:
        /* exactly (nbins & 3) qwords left; never write hist[nbins] */
        testb   $2, %dl
        je      .Lzero_one
        vmovdqu %xmm0, (%r9)                /* 2 qwords = 16 bytes       */
        addq    $16, %r9
.Lzero_one:
        testb   $1, %dl
        je      .Lzero_done
        movq    $0, (%r9)                   /* 1 qword = 8 bytes         */
.Lzero_done:

        /* ----------------------------------------------------------
         * Phase 2: counting loop, unrolled by 4 elements (32 bytes).
         *   %rcx  = hist base (unchanged to the very end)
         *   %rsi  = running data pointer
         *   %r11  = data + (n & ~3) * 8   (exact end of the core loop)
         * ---------------------------------------------------------- */
        movq    %rdi, %r11
        andq    $-4, %r11                   /* n & ~3                    */
        leaq    (%rsi,%r11,8), %r11         /* end = data + (n&~3)*8     */
        cmpq    %r11, %rsi
        je      .Ltail                      /* n = 1,2,3                 */

.Lloop:
        movq    (%rsi),   %rax
        movq    8(%rsi),  %rdx
        movq    16(%rsi), %r8
        movq    24(%rsi), %r9
        incq    (%rcx,%rax,8)               /* hist[data[i]]++           */
        incq    (%rcx,%rdx,8)
        incq    (%rcx,%r8,8)
        incq    (%rcx,%r9,8)
        addq    $32, %rsi
        cmpq    %r11, %rsi
        jne     .Lloop

        /* ----------------------------------------------------------
         * Phase 3: tail with exactly (n & 3) elements, no over-read.
         *   %rsi now equals data + (n & ~3) * 8
         * ---------------------------------------------------------- */
.Ltail:
        testb   $2, %dil                    /* n & 2 ?                   */
        je      .Ltail1
        movq    (%rsi), %rax
        incq    (%rcx,%rax,8)
        movq    8(%rsi), %rax
        incq    (%rcx,%rax,8)
        addq    $16, %rsi
.Ltail1:
        testb   $1, %dil                    /* n & 1 ?                   */
        je      .Ldone
        movq    (%rsi), %rax
        incq    (%rcx,%rax,8)
.Ldone:
        vzeroupper
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
