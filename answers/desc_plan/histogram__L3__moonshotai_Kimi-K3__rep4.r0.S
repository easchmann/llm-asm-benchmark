    .text
    .globl  histogram
    .type   histogram, @function

/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 arguments:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Phase 1 zeroes hist[0..nbins-1] with 32-byte vector stores plus a
 * scalar tail.  Phase 2 walks data once and increments hist[data[i]].
 * Phase 2 must be scalar: AVX2 has no scatter/conflict detection, so a
 * vectorized RMW would silently drop counts when a vector holds the same
 * bin twice.
 *
 * Clobbers only caller-saved registers (rax, rcx, rdx, rsi, rdi, r8,
 * ymm0); no stack is used and no callee-saved register is touched.
 */
histogram:
    /* ---- Phase 1: zero hist[0 .. nbins-1] ---- */
    movq    %rdx, %rax
    andq    $-4, %rax               /* nvec = nbins rounded down to a multiple of 4 */
    vpxor   %ymm0, %ymm0, %ymm0     /* ymm0 = 0 */
    xorl    %r8d, %r8d              /* i = 0 */

    cmpq    %rax, %r8               /* vector fill: while (i < nvec) */
    jae     .Ltail_test
.Lfill_vec:
    vmovdqu %ymm0, (%rcx,%r8,8)     /* hist[i..i+3] = 0 (never past hist[nbins-1]) */
    addq    $4, %r8
    cmpq    %rax, %r8
    jb      .Lfill_vec

.Ltail_test:
    cmpq    %rdx, %r8               /* scalar tail: while (i < nbins), 0..3 iterations */
    jae     .Lcount_setup
.Lfill_tail:
    movq    $0, (%rcx,%r8,8)        /* hist[i] = 0 */
    incq    %r8
    cmpq    %rdx, %r8
    jb      .Lfill_tail

    /* ---- Phase 2: count occurrences ---- */
.Lcount_setup:
    leaq    (%rsi,%rdi,8), %rdi     /* rdi = data + n (one-past-end pointer) */
                                    /* n >= 1 is guaranteed, so enter the loop directly */
.Lcount_loop:
    movq    (%rsi), %rax            /* rax = data[i], guaranteed in [0, nbins-1] */
    incq    (%rcx,%rax,8)           /* hist[data[i]]++ */
    addq    $8, %rsi
    cmpq    %rdi, %rsi
    jb      .Lcount_loop

    vzeroupper                      /* ymm0 was written; avoid AVX/SSE penalties */
    ret

    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
