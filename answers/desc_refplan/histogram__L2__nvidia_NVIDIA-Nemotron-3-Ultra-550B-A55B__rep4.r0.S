.section .text
.globl histogram
.type histogram, @function
histogram:
    /* ------------------------------------------------------------
     * Argument registers (System V AMD64 ABI):
     *   rdi = n        (number of data elements)
     *   rsi = data     (pointer to input array)
     *   rdx = nbins    (number of histogram bins)
     *   rcx = hist     (pointer to output histogram array)
     * ------------------------------------------------------------ */

    /* ---------- 1. Clear histogram array to zero ---------- */
    xorq    %r8, %r8            /* r8 = 0 (zero value) */
    xorq    %rax, %rax          /* rax = bin index */
    testq   %rdx, %rdx          /* nbins <= 0 ? */
    jle     .Lclear_done        /* (spec says nbins>=1, but be safe) */
.Lclear_loop:
    movq    %r8, (%rcx, %rax, 8)    /* hist[rax] = 0 */
    incq    %rax
    cmpq    %rdx, %rax
    jl      .Lclear_loop
.Lclear_done:

    /* ---------- 2. Count occurrences ---------- */
    xorq    %rax, %rax          /* rax = data index */
    testq   %rdi, %rdi          /* n <= 0 ? */
    jle     .Lcount_done        /* (spec says n>=1) */
.Lcount_loop:
    movq    (%rsi, %rax, 8), %r8    /* r8 = data[rax] */
    incq    (%rcx, %r8, 8)          /* ++hist[r8] */
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lcount_loop
.Lcount_done:

    ret
.size histogram, .-histogram
