/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI arguments:
 *      %rdi = n      number of elements in data
 *      %rsi = data   array of n 64-bit values, each in [0 .. nbins-1]
 *      %rdx = nbins  number of bins
 *      %rcx = hist   array of nbins 64-bit counters (output only)
 *
 * Only caller-saved registers are used (%rax %rcx %rdx %rdi %rsi
 * %r8 %r9 %r10 %r11), so no prologue/epilogue register saves are
 * needed and nothing on the stack is touched.
 *
 * The counters are cleared with 256-bit stores; since x86-64 has no
 * usable scatter instruction before AVX-512, the counting itself is
 * done with an 8-way unrolled scalar loop (loads and dependent
 * increment operations are interleaved so that up to 8 independent
 * read-modify-write chains are in flight).
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:

        /* ---------------------------------------------------------
         * Phase 1:  hist[0 .. nbins-1] = 0
         * --------------------------------------------------------- */
        vpxor   %ymm0, %ymm0, %ymm0          /* ymm0 = 0            */
        mov     %rcx, %rax                    /* rax = write pointer */
        mov     %rdx, %r8                     /* r8  = qwords left   */

        cmp     $16, %r8
        jb      .Lzero_ymm

        .p2align 4
.Lzero_bulk:                                  /* 128 bytes / pass    */
        vmovdqu %ymm0,    (%rax)
        vmovdqu %ymm0,  32(%rax)
        vmovdqu %ymm0,  64(%rax)
        vmovdqu %ymm0,  96(%rax)
        add     $128, %rax
        sub     $16, %r8
        cmp     $16, %r8
        jae     .Lzero_bulk

.Lzero_ymm:
        cmp     $4, %r8
        jb      .Lzero_scalar
.Lzero_ymm_loop:                              /* 32 bytes / pass     */
        vmovdqu %ymm0, (%rax)
        add     $32, %rax
        sub     $4, %r8
        cmp     $4, %r8
        jae     .Lzero_ymm_loop

.Lzero_scalar:                                /* 0 .. 3 qwords left  */
        test    %r8, %r8
        jz      .Lcount
.Lzero_scalar_loop:
        movq    $0, (%rax)
        add     $8, %rax
        dec     %r8
        jnz     .Lzero_scalar_loop

        /* ---------------------------------------------------------
         * Phase 2:  hist[data[i]]++
         *   %rdi = elements still to process
         *   %rsi = read pointer, %rcx = hist base
         * --------------------------------------------------------- */
.Lcount:
        cmp     $8, %rdi
        jb      .Ltail

        .p2align 4
.Lloop:                                       /* 8 elements / pass   */
        mov      (%rsi), %rax                 /* q0                  */
        mov     8(%rsi), %r8                  /* q1                  */
        mov    16(%rsi), %r9                  /* q2                  */
        mov    24(%rsi), %r10                 /* q3                  */
        incq   (%rcx,%rax,8)                  /* hist[q0]++          */
        incq   (%rcx,%r8,8)                   /* hist[q1]++          */
        mov    32(%rsi), %rax                 /* q4                  */
        mov    40(%rsi), %r8                  /* q5                  */
        incq   (%rcx,%r9,8)                   /* hist[q2]++          */
        incq   (%rcx,%r10,8)                  /* hist[q3]++          */
        mov    48(%rsi), %r9                  /* q6                  */
        mov    56(%rsi), %r10                 /* q7                  */
        incq   (%rcx,%rax,8)                  /* hist[q4]++          */
        incq   (%rcx,%r8,8)                   /* hist[q5]++          */
        incq   (%rcx,%r9,8)                   /* hist[q6]++          */
        incq   (%rcx,%r10,8)                  /* hist[q7]++          */
        add    $64, %rsi
        sub    $8, %rdi
        cmp    $8, %rdi
        jae    .Lloop

        /* ---------------------------------------------------------
         * Tail: 0 .. 7 remaining elements
         * --------------------------------------------------------- */
.Ltail:
        test   %rdi, %rdi
        jz     .Ldone
.Ltail_loop:
        mov    (%rsi), %rax
        incq   (%rcx,%rax,8)
        add    $8, %rsi
        dec    %rdi
        jnz    .Ltail_loop

.Ldone:
        vzeroupper                            /* no AVX/SSE penalty  */
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
