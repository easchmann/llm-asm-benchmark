        .text
        .globl  histogram
        .type   histogram, @function

/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64:
 *   rdi = n       (>= 1)
 *   rsi = data    (n elements, values in [0, nbins-1])
 *   rdx = nbins   (>= 1)
 *   rcx = hist    (nbins elements, output only)
 *
 * hist[b] = 0 for b in [0, nbins)
 * for i in [0, n): hist[data[i]] = hist[data[i]] + 1
 *
 * Only caller-saved registers are used; nothing is stored on the stack
 * and no calls are made.
 */
        .p2align 4
histogram:
        xorl    %r11d, %r11d            /* r11 = 0 (zero register for phase 1) */

        /* ---------- 1. clear hist: hist[b] = 0, b = 0 .. nbins-1 ---------- */
        xorl    %eax, %eax              /* b = 0 */
        movq    %rdx, %r8
        andq    $-4, %r8                /* limit = nbins & ~3 */
        testq   %r8, %r8
        jz      .Lzero_tail             /* nbins < 4 -> scalar tail only */

        .p2align 4
.Lzero4:
        movq    %r11, (%rcx,%rax,8)     /* 4 zero stores per iteration */
        movq    %r11, 8(%rcx,%rax,8)
        movq    %r11, 16(%rcx,%rax,8)
        movq    %r11, 24(%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %r8, %rax
        jb      .Lzero4

.Lzero_tail:
        cmpq    %rdx, %rax
        jae     .Lzero_done
.Lzero1:
        movq    %r11, (%rcx,%rax,8)     /* remaining bins */
        incq    %rax
        cmpq    %rdx, %rax
        jb      .Lzero1
.Lzero_done:

        /* ---------- 2. count: hist[data[i]]++ , i = 0 .. n-1 ---------- */
        xorl    %eax, %eax              /* i = 0 */
        movq    %rdi, %rdx              /* nbins is no longer needed */
        andq    $-4, %rdx               /* limit = n & ~3 */
        testq   %rdx, %rdx
        jz      .Lcount_tail            /* n < 4 -> scalar tail only */

        .p2align 4
.Lcount4:
        movq    (%rsi,%rax,8), %r8      /* load 4 values first ... */
        movq    8(%rsi,%rax,8), %r9
        movq    16(%rsi,%rax,8), %r10
        movq    24(%rsi,%rax,8), %r11
        incq    (%rcx,%r8,8)            /* ... then 4 independent increments */
        incq    (%rcx,%r9,8)
        incq    (%rcx,%r10,8)
        incq    (%rcx,%r11,8)
        addq    $4, %rax
        cmpq    %rdx, %rax
        jb      .Lcount4

.Lcount_tail:
        cmpq    %rdi, %rax
        jae     .Ldone
.Lcount1:
        movq    (%rsi,%rax,8), %r8
        incq    (%rcx,%r8,8)            /* r8 in [0, nbins-1] -> always in range */
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lcount1

.Ldone:
        ret

        .size   histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
